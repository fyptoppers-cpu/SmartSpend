"""Step 2.3: DELETE /transactions/{id} (soft delete, D23) against the real app + Supabase TEST project.
Balance rule D8: the balance can never go negative, so deleting income is refused when it would."""
import threading
import uuid
from datetime import date
from decimal import Decimal as D

import pytest
from sqlalchemy import select, text

from app.core import clock
from app.core.db import SessionLocal, engine
from app.core.errors import AppError
from app.models import Transaction, User, WalletProfile
from app.schemas import ExpenseIn
from app.services import wallet
from tests.conftest import category_id, expense, income, make_admin, register


def ok(r, status=201):
    assert r.status_code == status, r.text
    return r.json()


def balance(client, h):
    return client.get("/wallet/summary", headers=h).json()["current_balance"]


def delete(client, h, tx_id):
    return client.delete(f"/transactions/{tx_id}", headers=h)


def db_row(tx_id):
    with SessionLocal() as db:
        return db.execute(select(Transaction.amount, Transaction.merchant, Transaction.deleted_at,
                                 Transaction.category_id)
                          .where(Transaction.transaction_id == uuid.UUID(str(tx_id)))).one_or_none()


def error_code(r):
    return r.json()["error"]["code"]


# ---------- normal cases ----------

def test_DT01_delete_expense_restores_balance_and_hides_row(client):
    h = register(client)
    ok(income(client, h, "50000.00"))
    food = category_id(client, h, "Food")
    tx = ok(expense(client, h, "1450.00", "KFC Gulberg", food))
    assert balance(client, h) == "48550.00"

    body = ok(delete(client, h, tx["transaction_id"]), 200)
    assert body["transaction_id"] == tx["transaction_id"]
    assert body["tx_type"] == "EXPENSE" and body["amount"] == "1450.00"
    assert body["current_balance"] == "50000.00" and body["deleted_at"]
    assert balance(client, h) == "50000.00"

    # hidden from every read
    listing = client.get("/transactions", headers=h).json()
    assert listing["total"] == 1 and [t["tx_type"] for t in listing["items"]] == ["INCOME"]
    assert client.get(f"/transactions/{tx['transaction_id']}", headers=h).status_code == 404
    assert client.get("/transactions?q=kfc", headers=h).json()["total"] == 0
    assert client.get("/wallet/summary", headers=h).json()["month_expense"] == "0.00"
    # kept for audit, unchanged apart from deleted_at
    amount, merchant, deleted_at, cat = db_row(tx["transaction_id"])
    assert amount == D("1450.00") and merchant == "KFC Gulberg" and cat == food and deleted_at is not None


def test_DT02_delete_income_reduces_balance(client):
    h = register(client)
    ok(income(client, h, "50000.00", "Monthly salary"))
    bonus = ok(income(client, h, "12500.50", "Eid bonus"))
    body = ok(delete(client, h, bonus["transaction_id"]), 200)
    assert body["tx_type"] == "INCOME" and body["current_balance"] == "50000.00"
    assert client.get("/wallet/summary", headers=h).json()["month_income"] == "50000.00"


# ---------- boundaries (D8) ----------

def test_DT03_income_delete_equal_to_balance_ok_balance_becomes_zero(client):
    h = register(client)
    tx = ok(income(client, h, "25000.00"))
    assert ok(delete(client, h, tx["transaction_id"]), 200)["current_balance"] == "0.00"
    assert balance(client, h) == "0.00"


def test_DT04_income_delete_one_paisa_over_balance_refused_nothing_changes(client):
    h = register(client)
    tx = ok(income(client, h, "25000.00"))
    ok(expense(client, h, "0.01", "Easypaisa fee", category_id(client, h, "Bills")))   # balance 24999.99
    r = delete(client, h, tx["transaction_id"])
    assert r.status_code == 400 and error_code(r) == "INSUFFICIENT_BALANCE"
    assert "negative" in r.json()["error"]["message"]
    assert balance(client, h) == "24999.99"
    assert db_row(tx["transaction_id"]).deleted_at is None
    assert client.get(f"/transactions/{tx['transaction_id']}", headers=h).status_code == 200


def test_DT05_income_delete_allowed_after_expense_deleted_first(client):
    """Order matters only through the balance: undo the expense, then the income fits again."""
    h = register(client)
    inc = ok(income(client, h, "10000.00"))
    exp = ok(expense(client, h, "6000.00", "Imtiaz Supermarket", category_id(client, h, "Food")))
    assert error_code(delete(client, h, inc["transaction_id"])) == "INSUFFICIENT_BALANCE"
    ok(delete(client, h, exp["transaction_id"]), 200)
    assert ok(delete(client, h, inc["transaction_id"]), 200)["current_balance"] == "0.00"


def test_DT06_old_transaction_across_year_boundary_can_be_deleted(client):
    h = register(client)
    ok(income(client, h, "80000.00", tx_date=date(2025, 12, 31)))
    tx = ok(expense(client, h, "3200.00", "Daewoo Express", category_id(client, h, "Transport"),
                    tx_date=date(2026, 1, 1)))
    assert ok(delete(client, h, tx["transaction_id"]), 200)["current_balance"] == "80000.00"


# ---------- duplicates ----------

def test_DT07_second_delete_is_404_and_balance_restored_once(client):
    h = register(client)
    ok(income(client, h, "5000.00"))
    tx = ok(expense(client, h, "700.00", "Savour Foods", category_id(client, h, "Food")))
    ok(delete(client, h, tx["transaction_id"]), 200)
    r = delete(client, h, tx["transaction_id"])
    assert r.status_code == 404 and error_code(r) == "NOT_FOUND"
    assert balance(client, h) == "5000.00"


def test_DT08_resubmitting_a_deleted_transactions_client_ref_is_still_a_duplicate(client):
    h = register(client)
    ref = uuid.uuid4()
    tx = ok(income(client, h, "5000.00", ref=ref))
    ok(delete(client, h, tx["transaction_id"]), 200)
    r = income(client, h, "5000.00", ref=ref)
    assert r.status_code == 409 and error_code(r) == "DUPLICATE_SUBMISSION"
    assert balance(client, h) == "0.00"


def test_DT09_deleted_expense_category_cannot_be_changed(client):
    h = register(client)
    ok(income(client, h, "5000.00"))
    tx = ok(expense(client, h, "450.00", "Cheezious", category_id(client, h, "Food")))
    ok(delete(client, h, tx["transaction_id"]), 200)
    r = client.patch(f"/transactions/{tx['transaction_id']}/category", headers=h,
                     json={"category_id": category_id(client, h, "Shopping")})
    assert r.status_code == 404


# ---------- invalid input ----------

def test_DT10_unknown_or_malformed_id(client):
    h = register(client)
    assert error_code(delete(client, h, uuid.uuid4())) == "NOT_FOUND"
    assert delete(client, h, "not-a-uuid").status_code == 422
    assert delete(client, h, "123").status_code == 422
    assert client.delete("/transactions", headers=h).status_code == 405


# ---------- auth ----------

def test_DT11_auth_no_token_bad_token_admin_role(client):
    h = register(client)
    ok(income(client, h, "5000.00"))
    tx = ok(expense(client, h, "300.00", "Careem", category_id(client, h, "Transport")))
    path = f"/transactions/{tx['transaction_id']}"
    assert client.delete(path).status_code == 401
    assert client.delete(path, headers={"Authorization": "Bearer not.a.jwt"}).status_code == 401
    assert client.delete(path, headers=make_admin(client)).status_code == 403
    assert balance(client, h) == "4700.00" and db_row(tx["transaction_id"]).deleted_at is None


# ---------- cross-user isolation ----------

def test_DT12_other_users_transaction_is_404_and_untouched(client):
    a = register(client, email="a@example.com")
    b = register(client, email="b@example.com")
    ok(income(client, a, "9000.00"))
    ok(income(client, b, "9000.00"))
    tx = ok(expense(client, a, "1200.00", "Pizza Hut", category_id(client, a, "Food")))
    r = delete(client, b, tx["transaction_id"])
    assert r.status_code == 404 and error_code(r) == "NOT_FOUND"
    assert balance(client, a) == "7800.00" and balance(client, b) == "9000.00"
    assert db_row(tx["transaction_id"]).deleted_at is None


# ---------- Health Score ignores deleted rows ----------

def test_DT13_health_score_ignores_deleted_transactions(client, monkeypatch):
    """User A has extra transactions that are then deleted; user B never had them.
    Their Health Scores must be identical (this month's spend, last month, predictor history)."""
    monkeypatch.setattr(clock, "today", lambda: date(2027, 3, 15))
    a = register(client, email="a@example.com")
    b = register(client, email="b@example.com")
    for h in (a, b):
        ok(client.put("/profile", headers=h, json={"monthly_income": "100000.00", "emergency_reserve": "0.00",
                                                   "next_salary_date": "2027-03-31"}), 200)
        food = category_id(client, h, "Food")
        ok(income(client, h, "100000.00", "Monthly salary", tx_date=date(2027, 2, 1)))
        ok(expense(client, h, "30000.00", "Imtiaz Supermarket", food, tx_date=date(2027, 2, 10)))
        ok(expense(client, h, "12000.00", "KFC Gulberg", food, tx_date=date(2027, 3, 5)))
    food = category_id(client, a, "Food")
    # an old income would stretch A's predictor history back to Dec if it were still counted
    gone = [ok(expense(client, a, "9000.00", "Hardee's", food, tx_date=date(2027, 3, 10))),
            ok(expense(client, a, "7000.00", "Pizza Hut", food, tx_date=date(2027, 2, 20))),
            ok(income(client, a, "5000.00", "Freelance", tx_date=date(2026, 12, 1)))]
    for tx in gone:
        ok(delete(client, a, tx["transaction_id"]), 200)

    ha = client.get("/health-score", headers=a).json()
    hb = client.get("/health-score", headers=b).json()
    # D24 response keys (the 2.3 version compared the old b/s/t/a components)
    for key in ("score", "band", "month_income", "month_expense", "left", "spent_pct", "messages"):
        assert ha[key] == hb[key], key
    assert balance(client, a) == balance(client, b) == "58000.00"


# ---------- concurrency ----------

def _make_user(email, balance_amount="0.00"):
    with SessionLocal() as db:
        u = User(full_name="Race Test", email=email, password_hash="x", role="USER")
        u.profile = WalletProfile(current_balance=D(balance_amount))
        db.add(u)
        db.commit()
        return u.user_id


def _run_parallel(fns):
    barrier = threading.Barrier(len(fns))
    results = [None] * len(fns)

    def wrap(i, fn):
        barrier.wait()
        with SessionLocal() as db:
            try:
                fn(db)
                results[i] = "ok"
            except AppError as exc:
                results[i] = exc.code

    threads = [threading.Thread(target=wrap, args=(i, fn)) for i, fn in enumerate(fns)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    return results


def _db_balance(uid):
    with engine.connect() as c:
        return c.execute(text("SELECT current_balance FROM wallet_profiles WHERE user_id = :u"),
                         {"u": uid}).scalar_one()


def test_DT14_parallel_deletes_of_same_expense_restore_balance_once(client):
    h = register(client)
    ok(income(client, h, "2000.00"))
    tx = ok(expense(client, h, "500.00", "Gourmet Bakers", category_id(client, h, "Food")))
    with SessionLocal() as db:
        uid = db.scalar(select(User.user_id).where(User.email == "ayesha.khan@example.com"))
    tid = uuid.UUID(tx["transaction_id"])

    def do_delete(db):
        wallet.delete_transaction(db, db.get(User, uid), tid)

    results = _run_parallel([do_delete] * 8)
    assert results.count("ok") == 1 and results.count("NOT_FOUND") == 7
    assert _db_balance(uid) == D("2000.00")


def test_DT15_income_delete_racing_an_expense_never_goes_negative(client):
    """Balance 1000 from one income. In parallel: delete that income, and spend 500.
    Exactly one can win; the loser gets INSUFFICIENT_BALANCE; the balance stays >= 0 and matches the live rows."""
    for run in range(3):
        email = f"race{run}@example.com"
        h = register(client, email=email)
        inc = ok(income(client, h, "1000.00"))
        food = category_id(client, h, "Food")
        with SessionLocal() as db:
            uid = db.scalar(select(User.user_id).where(User.email == email))

        def do_delete(db):
            wallet.delete_transaction(db, db.get(User, uid), uuid.UUID(inc["transaction_id"]))

        def do_spend(db):
            wallet.add_expense(db, db.get(User, uid), ExpenseIn(
                merchant="Metro Cash & Carry", amount=D("500.00"), tx_date=clock.today(),
                client_ref=uuid.uuid4(), category_id=food))

        results = _run_parallel([do_delete, do_spend])
        assert sorted(results) == ["INSUFFICIENT_BALANCE", "ok"], results
        final = _db_balance(uid)
        assert final == (D("0.00") if results[0] == "ok" else D("500.00"))
        with engine.connect() as c:
            live = c.execute(text(
                "SELECT COALESCE(SUM(CASE WHEN tx_type='INCOME' THEN amount ELSE -amount END), 0) "
                "FROM transactions WHERE user_id = :u AND deleted_at IS NULL"), {"u": uid}).scalar_one()
        assert final == live and final >= 0


def test_DT16_service_layer_rejects_other_users_id_even_when_called_directly(client):
    a_id, b_id = _make_user("a@example.com", "0.00"), _make_user("b@example.com", "0.00")
    with SessionLocal() as db:
        db.add(Transaction(user_id=a_id, tx_type="INCOME", merchant="Salary", amount=D("100.00"),
                           tx_date=clock.today(), client_ref=uuid.uuid4()))
        db.get(WalletProfile, db.scalar(select(WalletProfile.profile_id).where(WalletProfile.user_id == a_id))
               ).current_balance = D("100.00")
        db.commit()
        tid = db.scalar(select(Transaction.transaction_id).where(Transaction.user_id == a_id))
    with SessionLocal() as db, pytest.raises(AppError) as err:
        wallet.delete_transaction(db, db.get(User, b_id), tid)
    assert err.value.code == "NOT_FOUND"
    assert _db_balance(a_id) == D("100.00")
