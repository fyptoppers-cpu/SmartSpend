"""Pure unit tests for the Health Score engine (FR-22, SRDS §5.6.3). No DB, no network, no clock."""
import json
import time
from decimal import Decimal as D

import pytest

from app.engines.health_score import BudgetInput, HealthResult, compute_health_score


@pytest.fixture(autouse=True)
def clean_db():
    """Overrides the DB-wiping autouse fixture in conftest.py: these tests never touch the DB."""
    yield


def hs(budgets=(), income="0", month_spend="0", predicted="0", last_month="0", anomalous=0, total_txns=0):
    return compute_health_score(
        budgets=list(budgets), income=D(income), month_spend=D(month_spend), predicted=D(predicted),
        last_month=D(last_month), anomalous=anomalous, total_txns=total_txns)


def perfect(**overrides):
    """All four components = 1 unless overridden: big income, no budgets, no history, no anomalies."""
    args = dict(income="100000.00", month_spend="0.00", predicted="0.00", last_month="0.00",
                anomalous=0, total_txns=0)
    args.update(overrides)
    return hs(**args)


WORKED_BUDGETS = [
    BudgetInput("Food", D("20000.00"), D("25000.00")),       # 5,000 over
    BudgetInput("Transport", D("15000.00"), D("12000.00")),
    BudgetInput("Bills", D("25000.00"), D("25000.00")),      # exactly at limit: not over
]


# ---------- worked example ----------

def test_HS01_worked_example():
    r = hs(WORKED_BUDGETS, income="100000.00", month_spend="70000.00", predicted="71500.00",
           last_month="65000.00", anomalous=2, total_txns=40)
    assert (r.b, r.s, r.t, r.a) == (D("0.9167"), D("1.0000"), D("0.9000"), D("0.0500"))
    assert r.score == D("94.08")
    assert r.band == "GREEN"


def test_HS02_worked_example_explanation():
    r = hs(WORKED_BUDGETS, income="100000.00", month_spend="70000.00", predicted="71500.00",
           last_month="65000.00", anomalous=2, total_txns=40)
    e = r.explanation
    assert set(e["components"]) == {"budget", "savings", "trend", "anomaly"}
    bud = e["components"]["budget"]
    assert bud["total_budget"] == "60000.00" and bud["total_overspend"] == "5000.00"
    assert bud["overspent"] == [{"category": "Food", "limit": "20000.00", "spent": "25000.00", "over": "5000.00"}]
    assert bud["weighted_points"] == "32.08"          # 0.35 × 0.9167 × 100 = 32.0845
    assert e["components"]["trend"]["change_pct"] == "10.00"
    assert e["components"]["anomaly"] == {"value": "0.0500", "weight": "0.20", "weighted_points": "19.00",
                                          "anomalous": 2, "total": 40}
    # ordered by points lost: budget 2.92, trend 2.00, anomaly 1.00; savings lost nothing
    assert e["messages"] == [
        "Food is PKR 5,000.00 over budget",
        "Spending is forecast to rise 10% over last month",
        "2 unusual transactions out of 40 this month",
    ]
    assert e["weakest"] == "budget"
    json.dumps(e)  # JSON-serializable


# ---------- edge cases ----------

def test_HS03_income_zero_gives_s_zero():
    r = hs(income="0.00", month_spend="5000.00")
    assert r.s == D("0.0000")
    assert "No monthly income is set, so savings can't be scored" in r.explanation["messages"]


def test_HS04_spend_above_income_gives_s_zero():
    r = hs(income="50000.00", month_spend="62000.00")
    assert r.s == D("0.0000")
    assert r.explanation["messages"][0] == \
        "You've spent PKR 62,000.00 this month, more than your PKR 50,000.00 income"


def test_HS05_partial_savings_message():
    r = hs(income="100000.00", month_spend="88000.00")    # saves 12% → S = 0.6
    assert r.s == D("0.6000")
    assert "You're saving 12% of income; the target is 20%" in r.explanation["messages"]


def test_HS06_no_budgets_gives_b_one():
    assert hs(income="1000.00").b == D("1.0000")


def test_HS07_overspend_larger_than_total_budget_clamps_b_to_zero():
    r = hs([BudgetInput("Shopping", D("10000.00"), D("45000.00"))], income="100000.00")
    assert r.b == D("0.0000")                             # 1 − 35000/10000 = −2.5 → 0, never negative


def test_HS08_all_limits_zero_uses_denominator_one():
    r = hs([BudgetInput("Food", D("0.00"), D("0.50")), BudgetInput("Other", D("0.00"), D("0.00"))])
    assert r.b == D("0.5000")                             # 1 − 0.50 / max(0, 1)
    r2 = hs([BudgetInput("Food", D("0.00"), D("3.00"))])
    assert r2.b == D("0.0000")


def test_HS09_last_month_zero_gives_t_one():
    assert hs(last_month="0.00", predicted="40000.00").t == D("1.0000")


def test_HS10_predicted_below_last_month_gives_t_one():
    r = hs(last_month="65000.00", predicted="50000.00")
    assert r.t == D("1.0000")
    assert r.explanation["components"]["trend"]["change_pct"] == "-23.08"


def test_HS11_predicted_three_times_last_month_gives_t_zero():
    assert hs(last_month="20000.00", predicted="60000.00").t == D("0.0000")


def test_HS12_no_transactions_gives_a_zero():
    assert hs(anomalous=0, total_txns=0).a == D("0.0000")


def test_HS13_all_anomalous_gives_a_one():
    r = hs(anomalous=7, total_txns=7)
    assert r.a == D("1.0000")
    assert r.explanation["components"]["anomaly"]["weighted_points"] == "0.00"


def test_HS14_brand_new_user_everything_zero():
    r = hs()
    # B 1 (no budgets), S 0 (no income), T 1 (no last month), A 0 (no txns) → 35 + 0 + 20 + 20
    assert (r.b, r.s, r.t, r.a) == (D("1.0000"), D("0.0000"), D("1.0000"), D("0.0000"))
    assert r.score == D("75.00") and r.band == "GREEN"


def test_HS15_nothing_lost_message():
    r = perfect()
    assert r.score == D("100.00")
    assert r.explanation["messages"] == ["All four areas are on track."]
    assert r.explanation["weakest"] is None


def test_HS16_messages_capped_at_four_and_never_say_fraud():
    r = hs([BudgetInput("Food", D("1000.00"), D("3000.00")), BudgetInput("Shopping", D("1000.00"), D("1500.00"))],
           income="10000.00", month_spend="9500.00", predicted="15000.00", last_month="10000.00",
           anomalous=3, total_txns=10)
    msgs = r.explanation["messages"]
    assert len(msgs) == 4
    assert "Food is PKR 2,000.00 over budget (and 1 more category)" in msgs
    assert all("fraud" not in m.lower() for m in msgs)
    assert "fraud" not in json.dumps(r.explanation).lower()


# ---------- band boundaries (B = 1, S = 0, T = 1 → score = 55 + 20·(1 − A); or B = S = 0 → 20 + 20·(1 − A)) ----------

@pytest.mark.parametrize("budget_case, anomalous, total, score, band", [
    ("b1", 1, 4, "70.00", "GREEN"),          # 55 + 20 × 0.75
    ("b1", 501, 2000, "69.99", "YELLOW"),    # 55 + 20 × 0.7495
    ("b0", 0, 0, "40.00", "YELLOW"),         # 0 + 0 + 20 + 20
    ("b0", 1, 2000, "39.99", "RED"),         # 20 + 20 × 0.9995
])
def test_HS17_band_boundaries(budget_case, anomalous, total, score, band):
    budgets = [] if budget_case == "b1" else [BudgetInput("Food", D("100.00"), D("500.00"))]
    r = hs(budgets, income="0.00", anomalous=anomalous, total_txns=total)
    assert r.score == D(score)
    assert r.band == band


# ---------- weight sensitivity ----------

def test_HS18_all_best_is_100_and_all_worst_is_0():
    assert perfect().score == D("100.00")
    worst = hs([BudgetInput("Food", D("100.00"), D("500.00"))], income="0.00", predicted="30000.00",
               last_month="10000.00", anomalous=5, total_txns=5)
    assert (worst.b, worst.s, worst.t, worst.a) == (D("0.0000"), D("0.0000"), D("0.0000"), D("1.0000"))
    assert worst.score == D("0.00") and worst.band == "RED"


@pytest.mark.parametrize("component, worst_kwargs, delta", [
    ("budget", {"budgets": [BudgetInput("Food", D("100.00"), D("500.00"))]}, "35.00"),
    ("savings", {"month_spend": "100000.00"}, "25.00"),
    ("trend", {"last_month": "10000.00", "predicted": "20000.00"}, "20.00"),
    ("anomaly", {"anomalous": 3, "total_txns": 3}, "20.00"),
])
def test_HS19_each_weight_moves_score_by_exactly_its_weight(component, worst_kwargs, delta):
    best = perfect()
    worst = perfect(**worst_kwargs)
    assert best.score - worst.score == D(delta)
    assert worst.explanation["weakest"] == component


# ---------- Decimal, rounding, determinism ----------

def test_HS20_types_and_precision():
    r = hs(WORKED_BUDGETS, income="100000.00", month_spend="70000.00", predicted="71500.00",
           last_month="65000.00", anomalous=1, total_txns=3)
    assert isinstance(r, HealthResult)
    for v in (r.b, r.s, r.t, r.a):
        assert isinstance(v, D) and v.as_tuple().exponent == -4
    assert isinstance(r.score, D) and r.score.as_tuple().exponent == -2
    assert r.a == D("0.3333")                             # 1/3 rounded half-up to 4 dp


def test_HS21_round_half_up_after_clamp():
    assert hs(anomalous=1, total_txns=16000).a == D("0.0001")   # 0.0000625 → 0.0001
    assert hs(anomalous=1, total_txns=40000).a == D("0.0000")   # 0.000025 → 0.0000
    # 0.00005 exactly: half-up → 0.0001 (half-even would give 0.0000)
    assert hs(anomalous=1, total_txns=20000).a == D("0.0001")


def test_HS22_deterministic_across_runs():
    args = dict(budgets=WORKED_BUDGETS, income="100000.00", month_spend="70000.00", predicted="71500.00",
                last_month="65000.00", anomalous=2, total_txns=40)
    first, second = hs(**args), hs(**args)
    assert first == second
    assert json.dumps(first.explanation, sort_keys=True) == json.dumps(second.explanation, sort_keys=True)


# ---------- exact output strings (str(value), not Decimal equality) ----------

def strings(r):
    return (str(r.b), str(r.s), str(r.t), str(r.a), str(r.score))


@pytest.mark.parametrize("case, kwargs, expected", [
    ("brand-new user, all 0", {},
     ("1.0000", "0.0000", "1.0000", "0.0000", "75.00")),
    ("income 0", {"month_spend": "5000.00", "last_month": "4000.00", "predicted": "4000.00",
                  "anomalous": 0, "total_txns": 3},
     ("1.0000", "0.0000", "1.0000", "0.0000", "75.00")),
    ("last_month 0", {"income": "100000.00", "month_spend": "10000.00", "predicted": "9000.00",
                      "total_txns": 2},
     ("1.0000", "1.0000", "1.0000", "0.0000", "100.00")),
    ("no budgets, no transactions", {"income": "100000.00"},
     ("1.0000", "1.0000", "1.0000", "0.0000", "100.00")),
    ("B clamped to 0", {"budgets": [BudgetInput("Shopping", D("10000.00"), D("45000.00"))],
                        "income": "100000.00", "month_spend": "45000.00"},
     ("0.0000", "1.0000", "1.0000", "0.0000", "65.00")),
    ("T clamped to 0", {"income": "100000.00", "month_spend": "20000.00", "last_month": "20000.00",
                        "predicted": "60000.00"},
     ("1.0000", "1.0000", "0.0000", "0.0000", "80.00")),
    ("all worst", {"budgets": [BudgetInput("Food", D("100.00"), D("500.00"))], "predicted": "30000.00",
                   "last_month": "10000.00", "anomalous": 5, "total_txns": 5},
     ("0.0000", "0.0000", "0.0000", "1.0000", "0.00")),
    ("worked example", {"budgets": WORKED_BUDGETS, "income": "100000.00", "month_spend": "70000.00",
                        "predicted": "71500.00", "last_month": "65000.00", "anomalous": 2, "total_txns": 40},
     ("0.9167", "1.0000", "0.9000", "0.0500", "94.08")),
])
def test_HS27_exact_strings(case, kwargs, expected):
    assert strings(hs(**kwargs)) == expected


def test_HS28_explanation_value_strings_are_4dp_on_special_paths():
    e = hs().explanation["components"]
    assert [e[k]["value"] for k in ("budget", "savings", "trend", "anomaly")] == \
        ["1.0000", "0.0000", "1.0000", "0.0000"]


# ---------- savings wording: spend == income vs spend > income ----------

def test_HS29_spend_equal_to_income_says_reaching():
    r = hs(income="100000.00", month_spend="100000.00")
    assert str(r.s) == "0.0000"
    assert "You've spent PKR 100,000.00 this month, reaching your PKR 100,000.00 income" in r.explanation["messages"]
    assert not any("more than" in m for m in r.explanation["messages"])


def test_HS30_spend_above_income_says_more_than():
    r = hs(income="100000.00", month_spend="100000.01")
    assert "You've spent PKR 100,000.01 this month, more than your PKR 100,000.00 income" in r.explanation["messages"]
    assert not any("reaching" in m for m in r.explanation["messages"])


# ---------- engine speed (no DB, no network) ----------

def test_HS26_engine_is_fast_on_50_budgets():
    """The engine is not the latency bottleneck: 50 budgets, 1000 runs, mean well under 5 ms."""
    budgets = [BudgetInput(f"Category {i:02d}", D("10000.00") + i, D("9000.00") + 37 * i) for i in range(50)]
    args = dict(budgets=budgets, income="250000.00", month_spend="480000.00", predicted="510000.00",
                last_month="470000.00", anomalous=3, total_txns=120)
    hs(**args)  # warm-up
    runs = 1000
    start = time.perf_counter()
    for _ in range(runs):
        hs(**args)
    mean_ms = (time.perf_counter() - start) / runs * 1000
    assert mean_ms < 5.0, f"mean {mean_ms:.3f} ms per call"


# ---------- invalid input ----------

@pytest.mark.parametrize("kwargs", [
    {"income": "-1.00"}, {"month_spend": "-0.01"}, {"predicted": "-5"}, {"last_month": "-100"},
    {"anomalous": -1}, {"total_txns": -1},
    {"budgets": [BudgetInput("Food", D("-1.00"), D("0.00"))]},
    {"budgets": [BudgetInput("Food", D("100.00"), D("-0.01"))]},
])
def test_HS23_negative_inputs_raise_value_error(kwargs):
    with pytest.raises(ValueError):
        hs(**kwargs)


def test_HS24_anomalous_more_than_total_raises():
    with pytest.raises(ValueError):
        hs(anomalous=5, total_txns=4)


def test_HS25_float_money_rejected():
    with pytest.raises(TypeError):
        compute_health_score(budgets=[], income=100000.0, month_spend=D("0"), predicted=D("0"),
                             last_month=D("0"), anomalous=0, total_txns=0)
