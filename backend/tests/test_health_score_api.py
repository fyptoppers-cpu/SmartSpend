"""GET /health-score and /health-score/history (D24: this month's income vs expenses) against the real app
+ Supabase TEST project. Replaces the Step 6.1 API tests of the four-part formula (user decision 2026-12-11).
The clock is pinned so month maths is deterministic."""
import os
import statistics
import time
import uuid
from datetime import date, datetime, timezone
from decimal import Decimal as D

import pytest
from sqlalchemy import func, select, text

from app.core import clock
from app.core.db import SessionLocal
from app.models import HealthScoreLog, User
from tests.conftest import category_id, expense, income, make_admin, register

TODAY = date(2027, 3, 15)


@pytest.fixture
def pinned_today(monkeypatch):
    monkeypatch.setattr(clock, "today", lambda: TODAY)
    return TODAY


def user_id(email="ayesha.khan@example.com"):
    with SessionLocal() as db:
        return db.scalar(select(User.user_id).where(User.email == email))


def log_rows(uid):
    with SessionLocal() as db:
        return db.execute(select(HealthScoreLog.score_value, HealthScoreLog.b_score, HealthScoreLog.s_score,
                                 HealthScoreLog.t_score, HealthScoreLog.a_score, HealthScoreLog.explanation)
                          .where(HealthScoreLog.user_id == uid)).all()


def ok(r, status=201):
    assert r.status_code == status, r.text
    return r.json()


def score(client, h):
    r = client.get("/health-score", headers=h)
    assert r.status_code == 200, r.text
    return r.json()


# ---------- normal case ----------

def test_HA01_this_month_income_vs_expenses_and_logged_once(client, pinned_today):
    h = register(client)
    food, transport = category_id(client, h, "Food"), category_id(client, h, "Transport")
    ok(income(client, h, "300000.00", "Last month salary", tx_date=date(2027, 2, 28)))   # last month: ignored
    ok(expense(client, h, "90000.00", "Daewoo Express", transport, tx_date=date(2027, 2, 20)))
    ok(income(client, h, "100000.00", "Monthly salary", tx_date=date(2027, 3, 1)))
    ok(expense(client, h, "45000.00", "Imtiaz Supermarket", food, tx_date=date(2027, 3, 2)))
    ok(expense(client, h, "24000.00", "Careem", transport, tx_date=date(2027, 3, 10)))
    ok(expense(client, h, "12000.00", "KFC Gulberg", food, tx_date=date(2027, 3, 15)))

    body = score(client, h)
    assert set(body) == {"score", "band", "month", "month_income", "month_expense", "left", "spent_pct",
                         "messages", "computed_at"}
    assert (body["score"], body["band"], body["month"]) == ("19.00", "RED", "2027-03-01")
    assert (body["month_income"], body["month_expense"], body["left"], body["spent_pct"]) == \
        ("100000.00", "81000.00", "19000.00", "81.00")
    assert body["messages"] == [
        "You have PKR 19,000.00 (19%) of this month's income left.",
        "Green means keeping at least 70% of your income: spending at most PKR 30,000.00 of PKR 100,000.00.",
    ]
    rows = log_rows(user_id())
    assert len(rows) == 1
    s, b, sc, t, a, expl = rows[0]
    assert s == D("19.00") and (b, sc, t, a) == (None, None, None, None)
    assert expl["formula"] == "income_ratio_v1" and expl["spent_pct"] == "81.00" and expl["month"] == "2027-03-01"


def test_HA02_profile_monthly_income_is_not_used(client, pinned_today):
    h = register(client)
    ok(client.put("/profile", headers=h, json={"monthly_income": "500000.00", "emergency_reserve": "0.00",
                                               "next_salary_date": "2027-03-31"}), 200)
    body = score(client, h)
    assert (body["score"], body["month_income"], body["spent_pct"]) == ("0.00", "0.00", None)
    assert body["messages"] == ["No income recorded this month yet. Add your income to see your score."]


def test_HA03_new_user_fixed_precision_strings(client):
    h = register(client)
    body = score(client, h)
    assert (body["score"], body["band"], body["month_income"], body["month_expense"], body["left"],
            body["spent_pct"]) == ("0.00", "RED", "0.00", "0.00", "0.00", None)


# ---------- boundaries ----------

@pytest.mark.parametrize("spent, expected_score, band", [
    ("30000.00", "70.00", "GREEN"), ("30010.00", "69.99", "YELLOW"),
    ("70000.00", "30.00", "YELLOW"), ("70010.00", "29.99", "RED"),
])
def test_HA04_band_edges_through_the_api(client, pinned_today, spent, expected_score, band):
    h = register(client)
    ok(income(client, h, "100000.00", tx_date=date(2027, 3, 1)))
    ok(expense(client, h, spent, "Hafeez Centre", category_id(client, h, "Shopping"), tx_date=date(2027, 3, 3)))
    body = score(client, h)
    assert (body["score"], body["band"]) == (expected_score, band)
    hist = client.get("/health-score/history", headers=h).json()
    assert (hist[0]["score"], hist[0]["band"]) == (expected_score, band)


def test_HA05_dec31_belongs_to_last_year_on_jan1(client, monkeypatch):
    monkeypatch.setattr(clock, "today", lambda: date(2027, 12, 31))
    h = register(client)
    ok(income(client, h, "60000.00", tx_date=date(2027, 12, 31)))
    ok(expense(client, h, "6000.00", "Gloria Jeans", category_id(client, h, "Food"), tx_date=date(2027, 12, 31)))
    assert score(client, h)["score"] == "90.00"
    monkeypatch.setattr(clock, "today", lambda: date(2028, 1, 1))
    body = score(client, h)
    assert (body["score"], body["month"], body["month_income"]) == ("0.00", "2028-01-01", "0.00")


def test_HA06_leap_day_counts_in_february(client, monkeypatch):
    monkeypatch.setattr(clock, "today", lambda: date(2028, 2, 29))
    h = register(client)
    ok(income(client, h, "80000.00", tx_date=date(2028, 2, 1)))
    ok(expense(client, h, "20000.00", "PSO Petrol", category_id(client, h, "Transport"), tx_date=date(2028, 2, 29)))
    body = score(client, h)
    assert (body["score"], body["band"], body["spent_pct"]) == ("75.00", "GREEN", "25.00")


def test_HA07_overspent_month(client, pinned_today):
    h = register(client)
    ok(income(client, h, "300000.00", tx_date=date(2027, 2, 1)))           # old balance pays for it
    ok(income(client, h, "50000.00", tx_date=date(2027, 3, 1)))
    ok(expense(client, h, "60000.00", "Dawlance", category_id(client, h, "Shopping"), tx_date=date(2027, 3, 4)))
    body = score(client, h)
    assert (body["score"], body["band"], body["left"], body["spent_pct"]) == ("0.00", "RED", "-10000.00", "120.00")
    assert body["messages"][0] == "You have spent PKR 10,000.00 more than your income this month."


def test_HA08_deleted_transactions_do_not_count(client, pinned_today):
    h = register(client)
    ok(income(client, h, "100000.00", tx_date=date(2027, 3, 1)))
    tx = ok(expense(client, h, "81000.00", "Al-Fatah", category_id(client, h, "Shopping"), tx_date=date(2027, 3, 2)))
    assert score(client, h)["score"] == "19.00"
    ok(client.delete(f"/transactions/{tx['transaction_id']}", headers=h), 200)
    assert score(client, h)["score"] == "100.00"


# ---------- auth ----------

def test_HA09_auth_required_and_role_checked(client):
    for path in ("/health-score", "/health-score/history"):
        r = client.get(path)
        assert r.status_code == 401 and r.json()["error"]["code"] == "UNAUTHORIZED"
        r = client.get(path, headers={"Authorization": "Bearer not.a.real.token"})
        assert r.status_code == 401 and r.json()["error"]["code"] == "INVALID_TOKEN"
    admin = make_admin(client)
    r = client.get("/health-score", headers=admin)
    assert r.status_code == 403 and r.json()["error"]["code"] == "FORBIDDEN"


def test_HA10_suspended_user_blocked(client):
    h = register(client)
    with SessionLocal() as db:
        db.execute(text("UPDATE users SET is_active = false WHERE email = :e"), {"e": "ayesha.khan@example.com"})
        db.commit()
    r = client.get("/health-score", headers=h)
    assert r.status_code == 403 and r.json()["error"]["code"] == "ACCOUNT_SUSPENDED"
    assert log_rows(user_id()) == []


# ---------- isolation ----------

def test_HA11_users_are_isolated(client, pinned_today):
    a = register(client)
    b = register(client, email="bilal.ahmed@example.com", name="Bilal Ahmed")
    ok(income(client, a, "90000.00", tx_date=date(2027, 3, 1)))
    ok(expense(client, a, "45000.00", "Kababjees", category_id(client, a, "Food"), tx_date=date(2027, 3, 5)))
    ok(income(client, b, "40000.00", tx_date=date(2027, 3, 1)))
    a_scores = [score(client, a)["score"] for _ in range(2)]
    assert a_scores == ["50.00", "50.00"]

    assert client.get("/health-score/history", headers=b).json() == []
    rb = score(client, b)
    assert (rb["score"], rb["month_income"], rb["month_expense"]) == ("100.00", "40000.00", "0.00")
    hist_a = client.get("/health-score/history", headers=a).json()
    hist_b = client.get("/health-score/history", headers=b).json()
    assert len(hist_a) == 2 and len(hist_b) == 1
    assert {x["hs_id"] for x in hist_a}.isdisjoint({x["hs_id"] for x in hist_b})


# ---------- history ----------

def test_HA12_history_newest_first_and_limit(client):
    h = register(client)
    for _ in range(3):
        score(client, h)
    hist = client.get("/health-score/history", headers=h).json()
    assert len(hist) == 3
    times = [x["computed_at"] for x in hist]
    assert times == sorted(times, reverse=True) and len(set(times)) == 3
    assert set(hist[0]) == {"hs_id", "score", "band", "computed_at"}
    two = client.get("/health-score/history", headers=h, params={"limit": 2}).json()
    assert [x["hs_id"] for x in two] == [x["hs_id"] for x in hist[:2]]


@pytest.mark.parametrize("limit", ["0", "101", "abc", "-1", "1.5"])
def test_HA13_history_limit_validation(client, limit):
    h = register(client)
    r = client.get("/health-score/history", headers=h, params={"limit": limit})
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "VALIDATION_ERROR" and "limit" in r.json()["error"]["fields"]


def test_HA14_history_limit_bounds_accepted(client):
    h = register(client)
    score(client, h)
    assert len(client.get("/health-score/history", headers=h, params={"limit": 1}).json()) == 1
    assert len(client.get("/health-score/history", headers=h, params={"limit": 100}).json()) == 1


def test_HA15_old_four_part_rows_still_listed_with_new_bands(client):
    """Rows written before D24 keep their b/s/t/a values; history shows them, banded by the D24 thresholds."""
    h = register(client)
    with SessionLocal() as db:
        db.add(HealthScoreLog(hs_id=uuid.uuid4(), user_id=user_id(), score_value=D("35.00"), b_score=D("1.0000"),
                              s_score=D("0.0000"), t_score=D("0.0000"), a_score=D("0.0000"),
                              explanation={"weakest": "savings"},
                              computed_at=datetime(2026, 12, 1, 9, 0, tzinfo=timezone.utc)))
        db.commit()
    score(client, h)
    hist = client.get("/health-score/history", headers=h).json()
    assert [(x["score"], x["band"]) for x in hist] == [("0.00", "RED"), ("35.00", "YELLOW")]


# ---------- latency (PR-01: CRUD ≤ 1.5 s) ----------

@pytest.mark.skipif(
    os.environ.get("RUN_LATENCY_TESTS") != "1",
    reason="PR-01 latency is measured against the deployed backend in Step 11.1; "
           "laptop→Sydney RTT (~150 ms per query) dominates locally.",
)
def test_HA16_latency_p95_under_1500ms(client):
    h = register(client)
    ok(income(client, h, "85000.00"))
    ok(expense(client, h, "1450.00", "KFC Gulberg", category_id(client, h, "Food")))
    score(client, h)  # warm-up
    base = []
    for _ in range(3):
        start = time.perf_counter()
        client.get("/health")
        base.append(time.perf_counter() - start)
    if statistics.median(base) > 0.5:
        pytest.skip(f"Network to the test DB is too slow for a fair timing (GET /health median "
                    f"{statistics.median(base):.2f}s)")
    timings = []
    for _ in range(10):
        start = time.perf_counter()
        assert client.get("/health-score", headers=h).status_code == 200
        timings.append(time.perf_counter() - start)
    p95 = sorted(timings)[-1]  # nearest-rank p95 of 10 samples = the slowest call
    assert p95 <= 1.5, f"p95 {p95:.3f}s, all: {[round(t, 3) for t in timings]}"
    with SessionLocal() as db:
        assert db.scalar(select(func.count()).select_from(HealthScoreLog)) == 11
