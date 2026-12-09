"""Step 2.1: FR-04, FR-05, FR-06, SR-03 + PROP §8 Point 6 edge cases."""
import threading
import uuid
from datetime import date, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import text

from app.core import clock
from app.core.db import SessionLocal, engine
from app.models import User
from app.schemas import ExpenseIn
from app.services import wallet
from tests.conftest import category_id, expense, income, register


def test_income_increases_balance(client):
    h = register(client)
    r = income(client, h, "50000.00")
    assert r.status_code == 201 and r.json()["category"] is None
    assert client.get("/wallet/summary", headers=h).json()["current_balance"] == "50000.00"


def test_expense_with_manual_category(client):
    h = register(client)
    income(client, h, "5000")
    r = expense(client, h, "1450.50", category_id=category_id(client, h, "Food"))
    assert r.status_code == 201
    assert r.json()["category"]["name"] == "Food" and r.json()["category_source"] == "USER"
    assert client.get("/wallet/summary", headers=h).json()["current_balance"] == "3549.50"


def test_expense_equal_to_balance_ok_one_paisa_more_rejected(client):
    h = register(client)
    income(client, h, "1000.00")
    food = category_id(client, h, "Food")
    r = expense(client, h, "1000.01", category_id=food)
    assert r.status_code == 400 and r.json()["error"]["code"] == "INSUFFICIENT_BALANCE"
    assert expense(client, h, "1000.00", category_id=food).status_code == 201
    assert client.get("/wallet/summary", headers=h).json()["current_balance"] == "0.00"


def test_new_user_zero_balance_cannot_spend(client):
    h = register(client)
    r = expense(client, h, "0.01", category_id=category_id(client, h, "Food"))
    assert r.status_code == 400 and r.json()["error"]["code"] == "INSUFFICIENT_BALANCE"


@pytest.mark.parametrize("amount", ["0", "0.00", "-5", "10.555", "abc", "", None, True, "NaN", "1e400"])
def test_bad_amounts_rejected(client, amount):
    h = register(client)
    r = income(client, h, amount)
    assert r.status_code == 422, (amount, r.text)


def test_amount_over_limit_rejected_and_at_limit_ok(client):
    h = register(client)
    assert income(client, h, "10000000.01").status_code == 400
    assert income(client, h, "10000000.00").status_code == 201


@pytest.mark.parametrize("merchant", ["", "   ", "A" * 101, "tab\tinside", None, 123])
def test_bad_merchant_rejected(client, merchant):
    h = register(client)
    assert income(client, h, "100", merchant=merchant).status_code == 422


@pytest.mark.parametrize("merchant", ["Café ☕ Lahore", "'; DROP TABLE transactions;--", "کراچی بیکری",
                                      "50% off_store", "A" * 100])
def test_special_merchants_stored_verbatim(client, merchant):
    h = register(client)
    r = income(client, h, "100", merchant=merchant)
    assert r.status_code == 201 and r.json()["merchant"] == merchant
    with engine.connect() as c:
        assert c.execute(text("SELECT count(*) FROM transactions")).scalar_one() == 1


def test_duplicate_client_ref_rejected_and_balance_counted_once(client):
    h = register(client)
    ref = uuid.uuid4()
    assert income(client, h, "500", ref=ref).status_code == 201
    r = income(client, h, "500", ref=ref)
    assert r.status_code == 409 and r.json()["error"]["code"] == "DUPLICATE_SUBMISSION"
    assert client.get("/wallet/summary", headers=h).json()["current_balance"] == "500.00"


def test_same_client_ref_allowed_for_different_users(client):
    a, b = register(client, email="a@example.com"), register(client, email="b@example.com")
    ref = uuid.uuid4()
    assert income(client, a, "1", ref=ref).status_code == 201
    assert income(client, b, "1", ref=ref).status_code == 201


def test_future_date_rejected_today_and_past_ok(client):
    h = register(client)
    assert income(client, h, "1", tx_date=clock.today() + timedelta(days=1)).status_code == 400
    assert income(client, h, "1", tx_date=clock.today()).status_code == 201
    assert income(client, h, "1", tx_date=date(2025, 12, 31)).status_code == 201


@pytest.mark.parametrize("bad", ["2026-02-30", "2026-13-01", "31-12-2025", "yesterday"])
def test_invalid_dates_rejected(client, bad):
    h = register(client)
    r = client.post("/transactions/income", headers=h, json={
        "merchant": "Salary", "amount": "1", "tx_date": bad, "client_ref": str(uuid.uuid4())})
    assert r.status_code == 422


def test_inactive_or_unknown_category_rejected(client):
    h = register(client)
    income(client, h, "1000")
    with engine.begin() as c:
        c.execute(text("UPDATE categories SET is_active = false WHERE name = 'Shopping'"))
    for cid in [9999, -1]:
        assert expense(client, h, "10", category_id=cid).status_code == 400
    cats = [c["name"] for c in client.get("/categories", headers=h).json()]
    assert "Shopping" not in cats
    with engine.connect() as c:
        shop = c.execute(text("SELECT category_id FROM categories WHERE name='Shopping'")).scalar_one()
    assert expense(client, h, "10", category_id=shop).status_code == 400


def test_income_cannot_carry_category(client):
    h = register(client)
    r = client.post("/transactions/income", headers=h, json={
        "merchant": "Salary", "amount": "1", "tx_date": str(clock.today()), "client_ref": str(uuid.uuid4()),
        "category_id": 1})
    assert r.status_code == 422


def test_users_cannot_see_or_touch_each_others_transactions(client):
    a, b = register(client, email="a@example.com"), register(client, email="b@example.com")
    income(client, a, "1000")
    tx = expense(client, a, "100", category_id=category_id(client, a, "Food")).json()
    assert client.get("/transactions", headers=b).json()["total"] == 0
    assert client.get(f"/transactions/{tx['transaction_id']}", headers=b).status_code == 404
    r = client.patch(f"/transactions/{tx['transaction_id']}/category", headers=b, json={"category_id": 1})
    assert r.status_code == 404
    assert client.get(f"/transactions/{uuid.uuid4()}", headers=a).status_code == 404
    assert client.get("/transactions/not-a-uuid", headers=a).status_code == 422


def test_search_filters_and_pagination(client):
    h = register(client)
    income(client, h, "10000", merchant="Monthly salary", tx_date=date(2025, 12, 31))
    food = category_id(client, h, "Food")
    expense(client, h, "500", merchant="KFC Gulberg", category_id=food, tx_date=date(2026, 1, 1))
    expense(client, h, "300", merchant="Savour Foods", category_id=food)
    expense(client, h, "200", merchant="50% off_store", category_id=category_id(client, h, "Shopping"))

    def get(qs):
        return client.get(f"/transactions?{qs}", headers=h).json()

    assert get("q=kfc")["total"] == 1                 # case-insensitive
    assert get("q=%20%20kfc%20")["total"] == 1        # surrounding spaces ignored
    assert get("q=%25")["total"] == 1                 # literal %, not a wildcard
    assert get("q=_")["total"] == 1                   # literal _, not a wildcard
    assert get("tx_type=INCOME")["total"] == 1
    assert get(f"category_id={food}")["total"] == 2
    assert get("date_from=2026-01-01&date_to=2026-01-01")["total"] == 1   # month boundary
    assert get("date_to=2025-12-31")["total"] == 1
    page = get("page=2&page_size=3")
    assert page["total"] == 4 and len(page["items"]) == 1
    assert client.get("/transactions?date_from=2026-02-01&date_to=2026-01-01", headers=h).status_code == 400
    assert client.get("/transactions?page_size=101", headers=h).status_code == 422
    assert client.get("/transactions?tx_type=REFUND", headers=h).status_code == 422


def test_summary_month_totals_ignore_previous_month(client):
    h = register(client)
    last_month = clock.today().replace(day=1) - timedelta(days=1)
    income(client, h, "100", tx_date=last_month)
    income(client, h, "250")
    s = client.get("/wallet/summary", headers=h).json()
    assert s["month_income"] == "250.00" and s["current_balance"] == "350.00"


def test_parallel_expenses_never_overdraw():
    """12 simultaneous Rs 100 expenses against Rs 600: exactly 6 succeed, balance ends at 0.00.
    (12 threads stays under the Supabase free-tier pooler connection limit.)"""
    with SessionLocal() as db:
        u = User(full_name="Race Test", email="race@example.com", password_hash="x", role="USER")
        from app.models import WalletProfile, Category
        u.profile = WalletProfile(current_balance=Decimal("600.00"))
        db.add(u)
        db.commit()
        uid = u.user_id
        food = db.query(Category).filter_by(name="Food").one().category_id

    results = []

    def spend():
        with SessionLocal() as db:
            user = db.get(User, uid)
            try:
                wallet.add_expense(db, user, ExpenseIn(merchant="Race", amount=Decimal("100.00"),
                                                       tx_date=clock.today(), client_ref=uuid.uuid4(),
                                                       category_id=food))
                results.append("ok")
            except Exception as exc:  # AppError INSUFFICIENT_BALANCE expected for the rest
                results.append(getattr(exc, "code", type(exc).__name__))

    threads = [threading.Thread(target=spend) for _ in range(12)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert results.count("ok") == 6
    assert results.count("INSUFFICIENT_BALANCE") == 6
    with engine.connect() as c:
        assert c.execute(text("SELECT current_balance FROM wallet_profiles")).scalar_one() == Decimal("0.00")
