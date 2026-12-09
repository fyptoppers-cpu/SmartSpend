"""Step 3.3: FR-19, FR-09, PR-02. Uses the keyword adapter where results must be deterministic,
and the trained model (if present) for the latency test on real merchant rows."""
import csv
import statistics
import time
from pathlib import Path

import pytest
from sqlalchemy import text

from app.ai import categorization
from app.ai.categorization import KeywordAdapter, TfidfLrAdapter, get_categorizer
from app.core.config import settings
from app.core.db import engine
from app.services import wallet
from tests.conftest import category_id, expense, income, register

MERCHANTS_CSV = Path(__file__).resolve().parents[2] / "ml" / "data" / "merchants" / "merchant_labels.csv"


@pytest.fixture
def keyword_ai(monkeypatch):
    monkeypatch.setattr(wallet, "get_categorizer", lambda: KeywordAdapter())


def test_expense_without_category_gets_ai_category(client, keyword_ai):
    h = register(client)
    income(client, h, "10000")
    r = expense(client, h, "6800", merchant="Sui Northern Gas bill")
    assert r.status_code == 201
    body = r.json()
    assert body["category"]["name"] == "Bills" and body["category_source"] == "AI"
    assert body["needs_confirmation"] is False and body["ai_confidence"] == 1.0


@pytest.mark.parametrize("merchant", ["ZRK Traders 2291", "12345", "xx", "؟؟؟"])
def test_unknown_merchant_falls_back_to_other_and_asks(client, keyword_ai, merchant):
    h = register(client)
    income(client, h, "1000")
    body = expense(client, h, "10", merchant=merchant).json()
    assert body["category"]["name"] == "Other"
    assert body["category_source"] == "AI_FALLBACK" and body["needs_confirmation"] is True


def test_override_changes_category_and_is_logged(client, keyword_ai):
    h = register(client)
    income(client, h, "1000")
    tx = expense(client, h, "10", merchant="ZRK Traders 2291").json()
    bills = category_id(client, h, "Bills")
    r = client.patch(f"/transactions/{tx['transaction_id']}/category", headers=h, json={"category_id": bills})
    assert r.status_code == 200
    body = r.json()
    assert body["category"]["name"] == "Bills" and body["category_source"] == "USER"
    assert body["is_manual_override"] is True and body["needs_confirmation"] is False
    with engine.connect() as c:
        row = c.execute(text("SELECT old_category_id, new_category_id, model_name FROM category_overrides")).one()
    assert row.new_category_id == bills and row.model_name == "keyword_rules"


def test_confirming_same_category_clears_the_question(client, keyword_ai):
    h = register(client)
    income(client, h, "1000")
    tx = expense(client, h, "10", merchant="ZRK Traders 2291").json()
    other = tx["category"]["category_id"]
    r = client.patch(f"/transactions/{tx['transaction_id']}/category", headers=h, json={"category_id": other})
    assert r.status_code == 200 and r.json()["needs_confirmation"] is False


def test_override_validation(client, keyword_ai):
    h = register(client)
    inc = income(client, h, "1000").json()
    tx = expense(client, h, "10", merchant="KFC restaurant").json()
    url = f"/transactions/{tx['transaction_id']}/category"
    assert client.patch(url, headers=h, json={"category_id": 9999}).status_code == 400
    assert client.patch(url, headers=h, json={"category_id": "Food"}).status_code == 422
    assert client.patch(url, headers=h, json={}).status_code == 422
    assert client.patch(url, headers=h, json={"category_id": 1, "x": 1}).status_code == 422
    r = client.patch(f"/transactions/{inc['transaction_id']}/category", headers=h, json={"category_id": 1})
    assert r.status_code == 400 and r.json()["error"]["code"] == "NOT_AN_EXPENSE"
    assert client.patch(url, json={"category_id": 1}).status_code == 401


def test_disabled_predicted_category_falls_back_to_other(client, keyword_ai):
    h = register(client)
    income(client, h, "1000")
    with engine.begin() as c:
        c.execute(text("UPDATE categories SET is_active = false WHERE name = 'Food'"))
    body = expense(client, h, "10", merchant="Pizza restaurant").json()
    assert body["category"]["name"] == "Other" and body["needs_confirmation"] is True


def test_missing_model_file_uses_keyword_fallback(monkeypatch):
    monkeypatch.setattr(settings, "categorizer_adapter", "tfidf_lr")
    monkeypatch.setattr(settings, "categorizer_model_path", "does/not/exist.joblib")
    get_categorizer.cache_clear()
    try:
        assert isinstance(get_categorizer(), KeywordAdapter)
    finally:
        get_categorizer.cache_clear()


def test_corrupt_model_file_uses_keyword_fallback(monkeypatch, tmp_path):
    bad = tmp_path / "bad.joblib"
    bad.write_bytes(b"not a model")
    monkeypatch.setattr(settings, "categorizer_adapter", "tfidf_lr")
    monkeypatch.setattr(settings, "categorizer_model_path", str(bad))
    get_categorizer.cache_clear()
    try:
        assert isinstance(get_categorizer(), KeywordAdapter)
    finally:
        get_categorizer.cache_clear()


def test_preview_endpoint(client, monkeypatch):
    monkeypatch.setattr(categorization, "get_categorizer", lambda: KeywordAdapter())
    from app.routers import wallet as wallet_router
    monkeypatch.setattr(wallet_router, "get_categorizer", lambda: KeywordAdapter())
    h = register(client)
    r = client.post("/ai/categorize", headers=h, json={"merchant": "Beaconhouse School fee"})
    assert r.status_code == 200 and r.json()["category"]["name"] == "Education"
    assert client.post("/ai/categorize", headers=h, json={"merchant": "   "}).status_code == 422


def test_trained_model_latency_p95_under_500ms():
    path = Path(settings.categorizer_model_path)
    if not path.is_file() or not MERCHANTS_CSV.is_file():
        pytest.skip("Train the model first: python ml/src/train_categorizer.py")
    model = TfidfLrAdapter(path)
    with MERCHANTS_CSV.open(encoding="utf-8") as f:
        names = [row["merchant"] for row in csv.DictReader(f)]
    timings = []
    for name in names:
        start = time.perf_counter()
        pred = model.predict(name)
        timings.append((time.perf_counter() - start) * 1000)
        assert 0.0 <= pred.confidence <= 1.0
    p95 = statistics.quantiles(timings, n=20)[18]
    assert p95 < 500, f"p95 = {p95:.1f} ms"
