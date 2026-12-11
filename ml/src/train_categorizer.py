"""Steps 3.1–3.2: merchant augmentation, baselines vs TF-IDF + Logistic Regression, model export.

Run from the project root:   python ml/src/train_categorizer.py
Writes:
  ml/data/processed/merchant_variants.csv     augmented dataset (with split column)
  ml/models/categorizer_tfidf_lr_v1.joblib     bundle loaded by backend/app/ai/categorization.py
  docs/ml_reports/categorization_baselines.md  metrics (produced by this code only)
  docs/ml_reports/confusion_matrix_tfidf_lr.png

Evaluation is split BY MERCHANT (StratifiedGroupKFold): every noisy variant of a merchant stays in
the same split, so the test score measures merchants the model has never seen, with no leakage.
"""
from __future__ import annotations

import hashlib
import json
import platform
import random
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

import joblib
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402
import sklearn  # noqa: E402
from sklearn.dummy import DummyClassifier  # noqa: E402
from sklearn.feature_extraction.text import TfidfVectorizer  # noqa: E402
from sklearn.linear_model import LogisticRegression  # noqa: E402
from sklearn.metrics import (  # noqa: E402
    ConfusionMatrixDisplay, accuracy_score, f1_score, precision_recall_fscore_support,
)
from sklearn.model_selection import StratifiedGroupKFold  # noqa: E402
from sklearn.pipeline import FeatureUnion, Pipeline  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "backend"))
from app.ai.keyword_rules import keyword_predict  # noqa: E402  (same rules as the backend)

SEED = 42
VARIANTS_PER_MERCHANT = 12
CLASSES = ["Food", "Transport", "Shopping", "Bills", "Education"]
FALLBACK = "Other"
SRC = ROOT / "ml" / "data" / "merchants" / "merchant_labels.csv"
OUT_DATA = ROOT / "ml" / "data" / "processed" / "merchant_variants.csv"
OUT_MODEL = ROOT / "ml" / "models" / "categorizer_tfidf_lr_v1.joblib"
OUT_REPORT = ROOT / "docs" / "ml_reports" / "categorization_baselines.md"
OUT_CM = ROOT / "docs" / "ml_reports" / "confusion_matrix_tfidf_lr.png"
CITIES = ["LHR", "KHI", "ISB", "RWP", "FSD", "MUX", "PEW", "Lahore", "Karachi", "Islamabad", "Gulberg", "DHA"]
SUFFIXES = ["PVT LTD", "(PVT) LTD", "PK", "POS", "Online", "Branch"]


# ---------- augmentation (PROP §8 Point 4: abbreviations, typos, casing, codes) ----------
def _abbreviate(text: str, rng: random.Random) -> str:
    words = text.split()
    i = rng.randrange(len(words))
    w = words[i]
    if len(w) > 4:
        words[i] = w[0] + re.sub(r"[aeiouAEIOU]", "", w[1:])
    return " ".join(words)


def _typo(text: str, rng: random.Random) -> str:
    if len(text) < 4:
        return text
    i = rng.randrange(1, len(text) - 1)
    op = rng.choice(["swap", "drop", "double"])
    if op == "swap":
        return text[:i] + text[i + 1] + text[i] + text[i + 2:]
    if op == "drop":
        return text[:i] + text[i + 1:]
    return text[:i] + text[i] + text[i:]


def make_variants(name: str, rng: random.Random, n: int) -> list[str]:
    out = {name}
    attempts = 0
    while len(out) < n and attempts < n * 20:
        attempts += 1
        v = name
        for step in rng.sample(["case", "city", "suffix", "code", "abbr", "typo", "prefix"], k=rng.randint(1, 3)):
            if step == "case":
                v = rng.choice([v.upper(), v.lower(), v.title()])
            elif step == "city":
                v = f"{v} {rng.choice(CITIES)}"
            elif step == "suffix":
                v = f"{v} {rng.choice(SUFFIXES)}"
            elif step == "code":
                v = f"{v} *{rng.randint(1000, 9999)}"
            elif step == "abbr":
                v = _abbreviate(v, rng)
            elif step == "typo":
                v = _typo(v, rng)
            elif step == "prefix":
                v = f"{rng.choice(['POS', 'PAY*', 'IBFT', 'CARD'])} {v}"
        out.add(v[:100])
    return sorted(out)


def build_dataset() -> pd.DataFrame:
    base = pd.read_csv(SRC).drop_duplicates()
    base["merchant"] = base["merchant"].str.strip()
    bad = set(base["category"]) - set(CLASSES)
    if bad:
        raise SystemExit(f"Unknown categories in {SRC}: {bad}")
    rng = random.Random(SEED)
    rows = []
    for gid, (name, cat) in enumerate(base[["merchant", "category"]].itertuples(index=False)):
        for v in make_variants(name, rng, VARIANTS_PER_MERCHANT):
            rows.append({"text": v, "label": cat, "group": gid, "base_merchant": name})
    return pd.DataFrame(rows)


def assign_splits(df: pd.DataFrame) -> pd.DataFrame:
    """80/10/10 by merchant group, stratified by label."""
    sgkf = StratifiedGroupKFold(n_splits=10, shuffle=True, random_state=SEED)
    folds = np.empty(len(df), dtype=int)
    for k, (_, idx) in enumerate(sgkf.split(df["text"], df["label"], df["group"])):
        folds[idx] = k
    df = df.copy()
    df["split"] = np.where(folds == 0, "test", np.where(folds == 1, "val", "train"))
    return df


# ---------- models ----------
def tfidf_lr(c: float) -> Pipeline:
    features = FeatureUnion([
        ("word", TfidfVectorizer(analyzer="word", ngram_range=(1, 2), lowercase=True, sublinear_tf=True)),
        ("char", TfidfVectorizer(analyzer="char_wb", ngram_range=(2, 5), lowercase=True, sublinear_tf=True)),
    ])
    return Pipeline([("features", features),
                     ("clf", LogisticRegression(C=c, max_iter=3000, class_weight="balanced", random_state=SEED))])


def metrics(y_true, y_pred) -> dict:
    p, r, f, _ = precision_recall_fscore_support(y_true, y_pred, labels=CLASSES, average="macro", zero_division=0)
    return {"accuracy": accuracy_score(y_true, y_pred), "precision_macro": p, "recall_macro": r, "f1_macro": f}


TARGET_PRECISION = 0.85  # auto-assign a category only when it is right at least 85% of the time


def choose_threshold(probs: np.ndarray, classes, y_true) -> tuple[float, list[dict]]:
    """Pick the confidence threshold on VALIDATION data: the lowest threshold whose accepted
    predictions reach TARGET_PRECISION (wrong auto-labels stay rare; everything below goes to
    'Other' + user confirmation). If no threshold reaches it, take the most accurate one."""
    pred = np.array(classes)[probs.argmax(1)]
    conf = probs.max(1)
    table = []
    for t in np.round(np.arange(0.20, 0.91, 0.05), 2):
        accepted = conf >= t
        acc = (pred[accepted] == np.asarray(y_true)[accepted]).mean() if accepted.any() else 0.0
        table.append({"threshold": float(t), "accepted_accuracy": float(acc), "coverage": float(accepted.mean())})
    ok = [r for r in table if r["accepted_accuracy"] >= TARGET_PRECISION and r["coverage"] > 0]
    best = ok[0] if ok else max(table, key=lambda r: r["accepted_accuracy"])
    return best["threshold"], table


def main() -> None:
    # The summary contains "≥"/"·"; Windows consoles default to cp1252 and would crash on print
    sys.stdout.reconfigure(encoding="utf-8")
    df = assign_splits(build_dataset())
    OUT_DATA.parent.mkdir(parents=True, exist_ok=True)
    df.to_csv(OUT_DATA, index=False)
    test_hash = hashlib.sha256(df[df.split == "test"].to_csv(index=False).encode()).hexdigest()
    train, val, test = (df[df.split == s] for s in ("train", "val", "test"))
    trval = pd.concat([train, val])

    # 5-fold grouped CV on train+val to choose C (PROP: 5-fold cross-validation)
    cv = StratifiedGroupKFold(n_splits=5, shuffle=True, random_state=SEED)
    cv_results = {}
    for c in [0.3, 1.0, 3.0, 10.0]:
        scores = []
        for tr_idx, va_idx in cv.split(trval["text"], trval["label"], trval["group"]):
            m = tfidf_lr(c).fit(trval["text"].iloc[tr_idx], trval["label"].iloc[tr_idx])
            scores.append(f1_score(trval["label"].iloc[va_idx], m.predict(trval["text"].iloc[va_idx]),
                                   average="macro"))
        cv_results[c] = (float(np.mean(scores)), float(np.std(scores)))
    best_c = max(cv_results, key=lambda c: cv_results[c][0])

    # threshold on validation, using a model trained on train only
    m_train = tfidf_lr(best_c).fit(train["text"], train["label"])
    threshold, thr_table = choose_threshold(m_train.predict_proba(val["text"]), m_train.classes_, val["label"])

    # final evaluation on the frozen test split (train+val fit)
    model = tfidf_lr(best_c).fit(trval["text"], trval["label"])
    results = {}
    majority = DummyClassifier(strategy="most_frequent").fit(trval["text"], trval["label"])
    results["Majority class"] = metrics(test["label"], majority.predict(test["text"]))
    kw = [keyword_predict(t) or FALLBACK for t in test["text"]]
    results["Keyword rules"] = metrics(test["label"], kw)
    lr_pred = model.predict(test["text"])
    results["TF-IDF + Logistic Regression"] = metrics(test["label"], lr_pred)
    conf = model.predict_proba(test["text"]).max(1)
    accepted = conf >= threshold
    with_fallback = np.where(accepted, lr_pred, FALLBACK)
    results["TF-IDF + LR with 'Other' fallback"] = metrics(test["label"], with_fallback)
    fallback_stats = {"coverage": float(accepted.mean()),
                      "accepted_accuracy": float((lr_pred[accepted] == test["label"].values[accepted]).mean())
                      if accepted.any() else 0.0}

    OUT_CM.parent.mkdir(parents=True, exist_ok=True)
    ConfusionMatrixDisplay.from_predictions(test["label"], lr_pred, labels=CLASSES, cmap="Greens",
                                            colorbar=False)
    plt.title("TF-IDF + LR — test set (unseen merchants)")
    plt.tight_layout()
    plt.savefig(OUT_CM, dpi=150)
    plt.close()

    # Second view: merchants the model knows, written in NEW ways (fresh seed, unseen strings)
    known = trval.drop_duplicates("base_merchant")[["base_merchant", "label"]]
    seen_rng = random.Random(SEED + 1)
    train_texts = set(trval["text"])
    seen_rows = [(v, lab) for name, lab in known.itertuples(index=False)
                 for v in make_variants(name, seen_rng, VARIANTS_PER_MERCHANT + 6)[: VARIANTS_PER_MERCHANT + 6]
                 if v not in train_texts]
    seen_df = pd.DataFrame(seen_rows, columns=["text", "label"])
    seen_results = {
        "Keyword rules": metrics(seen_df["label"], [keyword_predict(t) or FALLBACK for t in seen_df["text"]]),
        "TF-IDF + Logistic Regression": metrics(seen_df["label"], model.predict(seen_df["text"])),
    }

    beats = all(results["TF-IDF + Logistic Regression"]["f1_macro"] > results[b]["f1_macro"]
                for b in ("Majority class", "Keyword rules"))

    # deployable model: refit on ALL labelled data with the chosen settings
    final = tfidf_lr(best_c).fit(df["text"], df["label"])
    OUT_MODEL.parent.mkdir(parents=True, exist_ok=True)
    meta = {
        "model_name": "tfidf_lr_v1", "classes": CLASSES, "threshold": threshold, "C": best_c,
        "trained_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "sklearn": sklearn.__version__, "python": platform.python_version(),
        "test_sha256": test_hash, "test_metrics": results["TF-IDF + Logistic Regression"],
        "beats_baselines": beats,
    }
    joblib.dump({"pipeline": final, "threshold": threshold, "model_name": "tfidf_lr_v1",
                 "classes": CLASSES, "metrics": meta}, OUT_MODEL)
    OUT_MODEL.with_suffix(".json").write_text(json.dumps(meta, indent=2))

    # report
    counts = df.groupby(["split", "label"]).size().unstack(fill_value=0).reindex(columns=CLASSES)
    lines = [
        "# Categorization baselines (Steps 3.1–3.2)",
        f"Generated by `ml/src/train_categorizer.py` on {meta['trained_at']} · seed {SEED} · "
        f"scikit-learn {sklearn.__version__} · Python {meta['python']}",
        "",
        "## Data",
        f"- Source: `{SRC.relative_to(ROOT)}`: {df['base_merchant'].nunique()} real merchant names (team must verify labels)",
        f"- Augmented to {len(df)} rows ({VARIANTS_PER_MERCHANT} variants max per merchant: casing, city, suffix, "
        "card codes, abbreviations, typos, payment prefixes)",
        "- Split 80/10/10 **by merchant** (StratifiedGroupKFold): test merchants are never seen in training",
        f"- Test split SHA-256: `{test_hash[:16]}…`",
        "",
        counts.to_markdown(),
        "",
        "## 5-fold grouped CV on train+val (macro-F1, used to choose C)",
        "| C | mean | std |", "|---|---|---|",
        *[f"| {c} | {m:.3f} | {s:.3f} |" for c, (m, s) in cv_results.items()],
        f"\nChosen C = {best_c}",
        "",
        "## Test-set results (unseen merchants)",
        "| Model | Accuracy | Precision (macro) | Recall (macro) | F1 (macro) |", "|---|---|---|---|---|",
        *[f"| {k} | {v['accuracy']:.3f} | {v['precision_macro']:.3f} | {v['recall_macro']:.3f} | {v['f1_macro']:.3f} |"
          for k, v in results.items()],
        "",
        f"TF-IDF + LR beats every baseline on macro-F1: **{'YES' if beats else 'NO'}**",
        "",
        "## Known merchants, new spellings (fresh typos/abbreviations never seen in training)",
        f"{len(seen_df)} rows. This is the everyday case: a merchant the model knows, typed differently.",
        "",
        "| Model | Accuracy | F1 (macro) |", "|---|---|---|",
        *[f"| {k} | {v['accuracy']:.3f} | {v['f1_macro']:.3f} |" for k, v in seen_results.items()],
        "",
        "## Low-confidence fallback (D4)",
        f"- Rule: lowest threshold whose accepted predictions are ≥ {TARGET_PRECISION:.0%} correct on the **validation** split → **{threshold}**",
        f"- On test: {fallback_stats['coverage']:.1%} of expenses auto-categorized; accuracy on those "
        f"{fallback_stats['accepted_accuracy']:.1%}; the rest go to `Other` and ask the user to confirm.",
        "",
        "| Threshold | Accuracy on accepted (val) | Coverage (val) |", "|---|---|---|",
        *[f"| {r['threshold']:.2f} | {r['accepted_accuracy']:.3f} | {r['coverage']:.3f} |" for r in thr_table],
        "",
        "![confusion matrix](confusion_matrix_tfidf_lr.png)",
        "",
        "## Notes",
        "- Majority and keyword baselines are evaluated on the same frozen test split.",
        "- The keyword baseline uses only generic words (restaurant, fuel, university…), never brand names, "
        "and predicts `Other` (counted wrong) when nothing matches.",
        "- The deployed model is refit on all labelled rows after evaluation; the numbers above come from the "
        "held-out evaluation, not the refit.",
        "- DistilBERT (Step 3.4) must beat the TF-IDF + LR row on this same test split to replace it.",
    ]
    OUT_REPORT.parent.mkdir(parents=True, exist_ok=True)
    OUT_REPORT.write_text("\n".join(lines), encoding="utf-8")
    print("\n".join(lines[lines.index("## Test-set results (unseen merchants)"):lines.index("## Low-confidence fallback (D4)") + 4]))
    print(f"\nModel saved: {OUT_MODEL.relative_to(ROOT)}  (threshold {threshold})")


if __name__ == "__main__":
    main()
