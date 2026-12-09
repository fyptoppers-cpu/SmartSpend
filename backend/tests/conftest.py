"""Integration tests against the REAL Supabase **test** project (TEST_DATABASE_URL).
Before the first run:  $env:APP_ENV="test"; alembic upgrade head"""
import os
import uuid

os.environ["APP_ENV"] = "test"  # must happen before any app import

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import text  # noqa: E402

from app.core.config import settings  # noqa: E402
from app.core.db import SessionLocal, engine  # noqa: E402
from app.core.security import hash_password  # noqa: E402
from app.main import app  # noqa: E402
from app.models import User  # noqa: E402

if settings.test_database_url == settings.database_url:
    raise RuntimeError("TEST_DATABASE_URL equals DATABASE_URL: refusing to wipe the dev database.")

PASSWORD = "Wallet2026"


@pytest.fixture(autouse=True)
def clean_db():
    with engine.begin() as conn:
        # DELETE in dependency order (TRUNCATE … CASCADE would also empty ai_service_config)
        for table in ["category_overrides", "rescue_plan_items", "rescue_plans", "transactions", "budgets",
                      "bills", "health_score_logs", "admin_audit_logs", "wallet_profiles"]:
            conn.execute(text(f"DELETE FROM {table}"))
        conn.execute(text("UPDATE ai_service_config SET updated_by = NULL"))
        conn.execute(text("DELETE FROM users"))
        conn.execute(text("UPDATE categories SET is_active = true"))
    yield


@pytest.fixture
def client():
    with TestClient(app) as c:
        yield c


def register(client, email="ayesha.khan@example.com", name="Ayesha Khan", password=PASSWORD):
    r = client.post("/auth/register", json={"full_name": name, "email": email, "password": password})
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def make_admin(client, email="admin@smartspend.test"):
    with SessionLocal() as db:
        db.add(User(full_name="Admin", email=email, password_hash=hash_password(PASSWORD), role="ADMIN"))
        db.commit()
    r = client.post("/auth/login", json={"email": email, "password": PASSWORD})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def income(client, headers, amount="50000.00", merchant="Monthly salary", tx_date=None, ref=None):
    from app.core import clock
    return client.post("/transactions/income", headers=headers, json={
        "merchant": merchant, "amount": amount, "tx_date": str(tx_date or clock.today()),
        "client_ref": str(ref or uuid.uuid4())})


def expense(client, headers, amount="1450.00", merchant="KFC Gulberg", category_id=None, tx_date=None, ref=None):
    from app.core import clock
    body = {"merchant": merchant, "amount": amount, "tx_date": str(tx_date or clock.today()),
            "client_ref": str(ref or uuid.uuid4())}
    if category_id is not None:
        body["category_id"] = category_id
    return client.post("/transactions/expense", headers=headers, json=body)


def category_id(client, headers, name):
    cats = client.get("/categories", headers=headers).json()
    return next(c["category_id"] for c in cats if c["name"] == name)
