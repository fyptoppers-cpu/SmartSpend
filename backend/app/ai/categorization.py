"""Categorization adapters + registry (FR-19). Active adapter: CATEGORIZER_ADAPTER in .env
(admin switch through ai_service_config arrives in Step 10.3)."""
import logging
from functools import lru_cache
from pathlib import Path

import joblib

from app.ai.base import CategorizationAdapter, CategoryPrediction
from app.ai.keyword_rules import keyword_predict
from app.core.config import settings

logger = logging.getLogger("smartspend.ai")
FALLBACK = "Other"


class KeywordAdapter(CategorizationAdapter):
    name = "keyword_rules"

    def predict(self, merchant: str) -> CategoryPrediction:
        category = keyword_predict(merchant)
        if category is None:
            return CategoryPrediction(FALLBACK, 0.0, self.name, True)
        return CategoryPrediction(category, 1.0, self.name, False)

    def health(self) -> dict:
        return {"adapter": self.name, "ready": True}


class TfidfLrAdapter(CategorizationAdapter):
    """Loads the bundle written by ml/src/train_categorizer.py:
    {"pipeline", "classes", "threshold", "model_name", "metrics"}."""

    def __init__(self, model_path: str | Path):
        bundle = joblib.load(model_path)
        self.pipeline = bundle["pipeline"]
        self.threshold = float(bundle["threshold"])
        self.name = bundle.get("model_name", "tfidf_lr")

    def predict(self, merchant: str) -> CategoryPrediction:
        probs = self.pipeline.predict_proba([merchant])[0]
        best = int(probs.argmax())
        confidence = float(probs[best])
        category = str(self.pipeline.classes_[best])
        if confidence < self.threshold:
            return CategoryPrediction(FALLBACK, round(confidence, 4), self.name, True)
        return CategoryPrediction(category, round(confidence, 4), self.name, False)

    def health(self) -> dict:
        return {"adapter": self.name, "ready": True, "threshold": self.threshold}


@lru_cache
def get_categorizer() -> CategorizationAdapter:
    if settings.categorizer_adapter == "tfidf_lr":
        path = Path(settings.categorizer_model_path)
        if path.is_file():
            try:
                return TfidfLrAdapter(path)
            except Exception as exc:  # corrupt file, version mismatch …
                logger.warning("Could not load %s (%s); using keyword fallback", path, type(exc).__name__)
        else:
            logger.warning("Model file %s not found; using keyword fallback. "
                           "Run ml/src/train_categorizer.py to create it.", path)
    return KeywordAdapter()
