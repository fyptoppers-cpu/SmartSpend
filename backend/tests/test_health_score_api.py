"""Step 6.1: GET /health-score and /health-score/history against the real app + Supabase TEST project.
Inputs follow D20 (PLAN.md §3). The clock is pinned so month maths is deterministic."""
import os
import statistics
import time
from datetime import date
from decimal import Decimal as D

import pytest
from sqlalchemy import func, select, text

from app.core import clock
from app.core.db import SessionLocal
from app.engines.health_score import BudgetInput, compute_health_score
from app.models import Budget, HealthScoreLog, User
from tests.conftest import category_id, expense, income, make_admin, register

TODAY = date(2027, 3, 15)


@pytest.fixture
def pinned_today(monkeypatch):
    monkeypatch.setattr(clock, "today", lambda: TODAY)
    return TODAY


def user_id(email="ayesha.khan@example.com"):
    with SessionLocal() as db:
        return db.scalar(select(User.user_id).where(User.email == email))


def add_budget(uid, cat_id, month, limit, tier="FLEXIBLE"):
    with SessionLocal() as db:
        db.add(Budget(user_id=uid, category_id=cat_id, month=month, tier=tier, limit_amount=D(limit)))
        db.commit()


def log_rows(uid):
    with SessionLocal() as db:
        return db.execute(select(HealthScoreLog.score_value, HealthScoreLog.b_score, HealthScoreLog.s_score,
                                 HealthScoreLog.t_score, HealthScoreLog.a_score, HealthScoreLog.explanation)
                          .where(HealthScoreLog.user_id == uid)).all()


def ok(r, status=201):
    assert r.status_code == status, r.text
    return r


def set_income(client, h, amount):
    ok(client.put("/profile", headers=h, json={"monthly_income": amount, "emergency_reserve": "0.00",
                                               "next_salary_date": str(date(2027, 3, 31))}), 200)


# ---------- normal case ----------

def test_HA01_normal_user_matches_engine_and_logs_once(client, pinned_today):
    h = register(client)
    uid = user_id()
    set_income(client, h, "100000.00")
    food, transport = category_id(client, h, "Food"), category_id(client, h, "Transport")
    ok(income(client, h, "300000.00", tx_date=date(2026, 12, 1)))
    ok(expense(client, h, "75000.00", "Daewoo Express", transport, tx_date=date(2026, 12, 20)))
    ok(expense(client, h, "60000.00", "Faisal Movers", transport, tx_date=date(2027, 1, 10)))
    ok(expense(client, h, "60000.00", "Pizza Hut", food, tx_date=date(2027, 2, 28)))
    ok(expense(client, h, "15000.00", "KFC Gulberg", food, tx_date=date(2027, 3, 2)))
    ok(expense(client, h, "10000.00", "Hardee's", food, tx_date=date(2027, 3, 14)))
    ok(expense(client, h, "12000.00", "Careem", transport, tx_date=date(2027, 3, 15)))
    add_budget(uid, food, date(2027, 3, 1), "20000.00")
    add_budget(uid, transport, date(2027, 3, 1), "15000.00", tier="FLEXIBLE")
    add_budget(uid, food, date(2027, 2, 1), "1.00")                 # last month's budget: ignored

    r = client.get("/health-score", headers=h)
    assert r.status_code == 200, r.text
    body = r.json()

    expected = compute_health_score(
        budgets=[BudgetInput("Food", D("20000.00"), D("25000.00")),
                 BudgetInput("Transport", D("15000.00"), D("12000.00"))],
        income=D("100000.00"), month_spend=D("37000.00"), predicted=D("65000.00"),
        last_month=D("60000.00"), anomalous=0, total_txns=3)
    assert (body["b"], body["s"], body["t"], body["a"]) == ("0.8571", "1.0000", "0.9167", "0.0000")
    assert body["score"] == "93.33" == str(expected.score)
    assert body["band"] == "GREEN" == expected.band
    assert body["explanation"]["messages"] == expected.explanation["messages"] == [
        "Food is PKR 5,000.00 over budget", "Spending is forecast to rise 8.3% over last month"]
    assert body["explanation"]["components"] == expected.explanation["components"]
    assert body["explanation"]["month"] == "2027-03-01"
    assert body["explanation"]["predictor"] == "moving_average_3m"

    rows = log_rows(uid)
    assert len(rows) == 1
    assert (rows[0].score_value, rows[0].b_score, rows[0].t_score) == (D("93.33"), D("0.8571"), D("0.9167"))
    assert rows[0].explanation["weakest"] == "budget"


# ---------- new user ----------

def test_HA02_new_user_without_transactions(client):
    h = register(client)
    r = client.get("/health-score", headers=h)
    assert r.status_code == 200, r.text
    body = r.json()
    assert (body["score"], body["band"]) == ("75.00", "GREEN")      # B 1, S 0 (no income), T 1, A 0
    assert "No monthly income is set, so savings can't be scored" in body["explanation"]["messages"]
    assert len(log_rows(user_id())) == 1


def test_HA12_new_user_json_strings_are_fixed_precision(client):
    h = register(client)
    body = client.get("/health-score", headers=h).json()
    assert (body["score"], body["b"], body["s"], body["t"], body["a"]) == \
        ("75.00", "1.0000", "0.0000", "1.0000", "0.0000")
    comps = body["explanation"]["components"]
    assert [comps[k]["value"] for k in ("budget", "savings", "trend", "anomaly")] == \
        ["1.0000", "0.0000", "1.0000", "0.0000"]
    hist = client.get("/health-score/history", headers=h).json()
    assert (hist[0]["score"], hist[0]["b"], hist[0]["s"], hist[0]["t"], hist[0]["a"]) == \
        ("75.00", "1.0000", "0.0000", "1.0000", "0.0000")


# ---------- month boundary: Dec 31 → Jan 1 ----------

def test_HA03_dec31_counts_as_last_month_on_jan1(client, monkeypatch):
    monkeypatch.setattr(clock, "today", lambda: date(2027, 1, 1))
    h = register(client)
    ok(income(client, h, "50000.00", tx_date=date(2026, 12, 1)))
    ok(expense(client, h, "7000.00", "Bundu Khan", category_id(client, h, "Food"), tx_date=date(2026, 12, 31)))
    ok(expense(client, h, "1000.00", "Careem", category_id(client, h, "Transport"), tx_date=date(2027, 1, 1)))
    e = client.get("/health-score", headers=h).json()["explanation"]
    assert e["month"] == "2027-01-01"
    assert e["components"]["savings"]["month_spend"] == "1000.00"
    assert e["components"]["trend"]["last_month"] == "7000.00"
    assert e["components"]["trend"]["predicted"] == "7000.00"     # only Dec 2026 is a completed month
    assert e["components"]["anomaly"]["total"] == 1


# ---------- auth ----------

def test_HA04_auth_required_and_role_checked(client):
    for path in ("/health-score", "/health-score/history"):
        r = client.get(path)
        assert r.status_code == 401 and r.json()["error"]["code"] == "UNAUTHORIZED"
        r = client.get(path, headers={"Authorization": "Bearer not.a.real.token"})
        assert r.status_code == 401 and r.json()["error"]["code"] == "INVALID_TOKEN"
    admin = make_admin(client)
    r = client.get("/health-score", headers=admin)
    assert r.status_code == 403 and r.json()["error"]["code"] == "FORBIDDEN"


def test_HA05_suspended_user_blocked(client):
    h = register(client)
    with SessionLocal() as db:
        db.execute(text("UPDATE users SET is_active = false WHERE email = :e"), {"e": "ayesha.khan@example.com"})
        db.commit()
    r = client.get("/health-score", headers=h)
    assert r.status_code == 403 and r.json()["error"]["code"] == "ACCOUNT_SUSPENDED"
    assert log_rows(user_id()) == []


# ---------- isolation ----------

def test_HA06_users_are_isolated(client, pinned_today):
    a = register(client)
    b = register(client, email="bilal.ahmed@example.com", name="Bilal Ahmed")
    ok(income(client, a, "90000.00", tx_date=date(2027, 3, 1)))
    ok(expense(client, a, "45000.00", "Kababjees", category_id(client, a, "Food"), tx_date=date(2027, 3, 5)))
    add_budget(user_id(), category_id(client, a, "Food"), date(2027, 3, 1), "1000.00")
    a_scores = [client.get("/health-score", headers=a).json()["score"] for _ in range(2)]

    assert client.get("/health-score/history", headers=b).json() == []
    rb = client.get("/health-score", headers=b).json()
    assert rb["score"] == "75.00" and rb["b"] == "1.0000"                  # A's budget/spend don't leak
    assert rb["explanation"]["components"]["savings"]["month_spend"] == "0.00"
    hist_a = client.get("/health-score/history", headers=a).json()
    hist_b = client.get("/health-score/history", headers=b).json()
    assert len(hist_a) == 2 and len(hist_b) == 1
    assert {x["hs_id"] for x in hist_a}.isdisjoint({x["hs_id"] for x in hist_b})
    assert [x["score"] for x in hist_a] == a_scores


# ---------- history ----------

def test_HA07_history_newest_first_and_limit(client):
    h = register(client)
    for _ in range(3):
        assert client.get("/health-score", headers=h).status_code == 200
    hist = client.get("/health-score/history", headers=h).json()
    assert len(hist) == 3
    times = [x["computed_at"] for x in hist]
    assert times == sorted(times, reverse=True) and len(set(times)) == 3
    assert set(hist[0]) == {"hs_id", "score", "band", "b", "s", "t", "a", "computed_at"}
    two = client.get("/health-score/history", headers=h, params={"limit": 2}).json()
    assert [x["hs_id"] for x in two] == [x["hs_id"] for x in hist[:2]]


@pytest.mark.parametrize("limit", ["0", "101", "abc", "-1", "1.5"])
def test_HA08_history_limit_validation(client, limit):
    h = register(client)
    r = client.get("/health-score/history", headers=h, params={"limit": limit})
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "VALIDATION_ERROR" and "limit" in r.json()["error"]["fields"]


def test_HA09_history_limit_bounds_accepted(client):
    h = register(client)
    client.get("/health-score", headers=h)
    assert len(client.get("/health-score/history", headers=h, params={"limit": 1}).json()) == 1
    assert len(client.get("/health-score/history", headers=h, params={"limit": 100}).json()) == 1


# ---------- DB constraints accept the extremes ----------

def test_HA10_worst_case_values_stored(client, pinned_today):
    h = register(client)
    uid = user_id()
    set_income(client, h, "10000.00")
    food, transport = category_id(client, h, "Food"), category_id(client, h, "Transport")
    ok(income(client, h, "400000.00", tx_date=date(2026, 12, 1)))
    ok(expense(client, h, "90000.00", "Skyways", transport, tx_date=date(2026, 12, 5)))
    ok(expense(client, h, "90000.00", "Pakistan Railways", transport, tx_date=date(2027, 1, 5)))
    ok(expense(client, h, "10000.00", "Subway", food, tx_date=date(2027, 2, 5)))
    ok(expense(client, h, "30000.00", "Cheezious", food, tx_date=date(2027, 3, 5)))
    add_budget(uid, food, date(2027, 3, 1), "5000.00")
    body = client.get("/health-score", headers=h).json()
    # B 0 (25,000 over a 5,000 budget), S 0 (spend > income), T 0 (forecast 63,333.33 vs 10,000), A 0
    assert (body["b"], body["s"], body["t"], body["a"]) == ("0.0000", "0.0000", "0.0000", "0.0000")
    assert (body["score"], body["band"]) == ("20.00", "RED")
    row = log_rows(uid)[0]
    assert (row.score_value, row.b_score, row.s_score, row.t_score, row.a_score) == \
        (D("20.00"), D("0.0000"), D("0.0000"), D("0.0000"), D("0.0000"))
    assert len(body["explanation"]["messages"]) == 3


# ---------- latency (PR-01: CRUD ≤ 1.5 s) ----------

@pytest.mark.skipif(
    os.environ.get("RUN_LATENCY_TESTS") != "1",
    reason="PR-01 latency is measured against the deployed backend in Step 11.1; "
           "laptop→Sydney RTT (~150 ms × 7 queries) dominates locally.",
)
def test_HA11_latency_p95_under_1500ms(client):
    h = register(client)
    ok(income(client, h, "85000.00"))
    ok(expense(client, h, "1450.00", "KFC Gulberg", category_id(client, h, "Food")))
    client.get("/health-score", headers=h)  # warm-up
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
