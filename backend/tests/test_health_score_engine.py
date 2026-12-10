"""Pure unit tests for the Health Score engine, D24 (income vs expenses). No DB, no network, no clock.
Replaces the Step 6.1 tests of the SRDS four-part formula, which the user replaced on 2026-12-11."""
import time
from decimal import Decimal as D

import pytest

from app.engines.health_score import FORMULA, band_for, compute_health_score


@pytest.fixture(autouse=True)
def clean_db():
    """Overrides the DB-wiping autouse fixture in conftest.py: these tests never touch the DB."""
    yield


def hs(income, expenses):
    return compute_health_score(income=D(income), expenses=D(expenses))


# ---------- normal ----------

def test_HI01_user_example_81_percent_spent():
    r = hs("100000.00", "81000.00")
    assert (str(r.score), r.band) == ("19.00", "RED")
    assert (str(r.income), str(r.expenses), str(r.left), str(r.spent_pct)) == \
        ("100000.00", "81000.00", "19000.00", "81.00")
    assert r.messages == [
        "You have PKR 19,000.00 (19%) of this month's income left.",
        "Green means keeping at least 70% of your income: spending at most PKR 30,000.00 of PKR 100,000.00.",
    ]


def test_HI02_green_has_one_message():
    r = hs("85000.00", "12750.00")  # 15% spent
    assert (str(r.score), r.band, str(r.spent_pct)) == ("85.00", "GREEN", "15.00")
    assert r.messages == ["You have PKR 72,250.00 (85%) of this month's income left."]


# ---------- band boundaries (≥ 70 green, 30 to < 70 amber, < 30 red) ----------

@pytest.mark.parametrize("expenses, score, band", [
    ("0.00", "100.00", "GREEN"),
    ("30000.00", "70.00", "GREEN"),
    ("30010.00", "69.99", "YELLOW"),
    ("50000.00", "50.00", "YELLOW"),     # the 50-70 gap the user left: amber (D24)
    ("70000.00", "30.00", "YELLOW"),
    ("70010.00", "29.99", "RED"),
    ("100000.00", "0.00", "RED"),
])
def test_HI03_band_boundaries(expenses, score, band):
    r = hs("100000.00", expenses)
    assert (str(r.score), r.band) == (score, band)


@pytest.mark.parametrize("score, band", [
    ("100", "GREEN"), ("70.00", "GREEN"), ("69.99", "YELLOW"), ("30.00", "YELLOW"), ("29.99", "RED"), ("0", "RED"),
])
def test_HI04_band_for(score, band):
    assert band_for(D(score)) == band


# ---------- edges ----------

def test_HI05_spent_exactly_all_income():
    r = hs("50000.00", "50000.00")
    assert (str(r.score), r.band, str(r.left), str(r.spent_pct)) == ("0.00", "RED", "0.00", "100.00")
    assert r.messages[0] == "You have spent all of this month's income."


def test_HI06_spent_more_than_income_clamps_to_zero():
    r = hs("50000.00", "60000.00")
    assert (str(r.score), r.band, str(r.left), str(r.spent_pct)) == ("0.00", "RED", "-10000.00", "120.00")
    assert r.messages[0] == "You have spent PKR 10,000.00 more than your income this month."


def test_HI07_no_income_no_expenses():
    r = hs("0", "0")
    assert (str(r.score), r.band, r.spent_pct, str(r.income), str(r.expenses)) == ("0.00", "RED", None, "0.00", "0.00")
    assert r.messages == ["No income recorded this month yet. Add your income to see your score."]


def test_HI08_no_income_but_expenses():
    r = hs("0.00", "1450.00")
    assert (str(r.score), r.spent_pct, str(r.left)) == ("0.00", None, "-1450.00")
    assert r.messages[1] == "You have spent PKR 1,450.00 this month."


def test_HI09_round_half_up():
    assert str(hs("3.00", "1.00").score) == "66.67"            # 66.666…
    r = hs("200.00", "0.01")                                    # 99.995 → 100.00, spent 0.005 → 0.01
    assert (str(r.score), str(r.spent_pct)) == ("100.00", "0.01")
    assert str(hs("8.00", "1.00").score) == "87.50"


def test_HI10_smallest_and_largest_amounts():
    assert str(hs("0.01", "0.00").score) == "100.00"
    assert str(hs("0.01", "0.01").score) == "0.00"
    r = hs("999999999999.99", "1.00")
    assert (str(r.score), str(r.left)) == ("100.00", "999999999998.99")
    assert str(hs("999999999999.99", "999999999998.99").score) == "0.00"


def test_HI11_more_spending_never_raises_the_score():
    scores = [hs("60000.00", str(e)).score for e in range(0, 70001, 2500)]
    assert scores == sorted(scores, reverse=True)


def test_HI12_every_path_returns_2dp_strings():
    for income, expenses in [("0", "0"), ("100", "0"), ("100", "100"), ("100", "250"), ("3", "1"), ("1E+2", "5E+1")]:
        r = hs(income, expenses)
        for value in (r.score, r.income, r.expenses, r.left):
            assert value.as_tuple().exponent == -2, (income, expenses, value)
        if r.spent_pct is not None:
            assert r.spent_pct.as_tuple().exponent == -2


def test_HI13_formula_name_and_no_fraud_wording():
    assert FORMULA == "income_ratio_v1"
    for income, expenses in [("0", "0"), ("0", "5"), ("100", "10"), ("100", "50"), ("100", "100"), ("100", "300")]:
        for m in hs(income, expenses).messages:
            assert "fraud" not in m.lower()


def test_HI14_deterministic():
    runs = {(str(r.score), r.band, tuple(r.messages)) for r in (hs("123456.78", "98765.43") for _ in range(50))}
    assert runs == {("20.00", "RED", (
        "You have PKR 24,691.35 (20%) of this month's income left.",
        "Green means keeping at least 70% of your income: spending at most PKR 37,037.03 of PKR 123,456.78.",
    ))}


def test_HI15_fast():
    start = time.perf_counter()
    for _ in range(1000):
        hs("100000.00", "81000.00")
    assert (time.perf_counter() - start) / 1000 < 0.005


# ---------- invalid input ----------

@pytest.mark.parametrize("income, expenses, exc", [
    (100.0, D("1"), TypeError), (D("1"), 5, TypeError), (True, D("1"), TypeError), ("100", D("1"), TypeError),
    (D("-0.01"), D("0"), ValueError), (D("100"), D("-1"), ValueError),
    (D("NaN"), D("0"), ValueError), (D("100"), D("Infinity"), ValueError),
])
def test_HI16_bad_inputs_rejected(income, expenses, exc):
    with pytest.raises(exc):
        compute_health_score(income=income, expenses=expenses)
