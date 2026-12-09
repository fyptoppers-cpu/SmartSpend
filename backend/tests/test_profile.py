"""Step 1.2: FR-03 + SRDS T3.2 (negative values / invalid dates rejected)."""
from datetime import timedelta

import pytest

from app.core import clock
from tests.conftest import register


def body(**over):
    b = {"monthly_income": "85000.00", "emergency_reserve": "15000.00",
         "next_salary_date": str(clock.today() + timedelta(days=9))}
    b.update(over)
    return b


def test_profile_save_and_read_back(client):
    h = register(client)
    r = client.put("/profile", headers=h, json=body())
    assert r.status_code == 200 and r.json()["monthly_income"] == "85000.00"
    assert client.get("/auth/me", headers=h).json()["profile_complete"] is True


def test_salary_today_allowed_yesterday_rejected(client):
    h = register(client)
    assert client.put("/profile", headers=h, json=body(next_salary_date=str(clock.today()))).status_code == 200
    r = client.put("/profile", headers=h, json=body(next_salary_date=str(clock.today() - timedelta(days=1))))
    assert r.status_code == 400 and "next_salary_date" in r.json()["error"]["fields"]


def test_zero_income_and_reserve_allowed(client):
    h = register(client)
    assert client.put("/profile", headers=h, json=body(monthly_income="0", emergency_reserve="0")).status_code == 200


@pytest.mark.parametrize("field,value", [
    ("monthly_income", "-1"), ("emergency_reserve", "-0.01"), ("monthly_income", "100.123"),
    ("monthly_income", "abc"), ("monthly_income", None), ("monthly_income", "NaN"), ("monthly_income", "Infinity"),
    ("monthly_income", "1000000000000.00"),  # 13 integer digits > NUMERIC(14,2)
    ("next_salary_date", "2026-02-30"), ("next_salary_date", "09/12/2026"), ("next_salary_date", ""),
    ("next_salary_date", None),
])
def test_invalid_values_rejected(client, field, value):
    h = register(client)
    r = client.put("/profile", headers=h, json=body(**{field: value}))
    assert r.status_code == 422, r.text
    assert field in r.json()["error"]["fields"]


def test_unknown_field_and_balance_cannot_be_set(client):
    h = register(client)
    r = client.put("/profile", headers=h, json=body(current_balance="999999"))
    assert r.status_code == 422


def test_profile_requires_login(client):
    assert client.get("/profile").status_code == 401
    assert client.put("/profile", json=body()).status_code == 401


def test_profiles_are_isolated(client):
    a = register(client, email="a@example.com")
    b = register(client, email="b@example.com")
    client.put("/profile", headers=a, json=body(monthly_income="111.00"))
    assert client.get("/profile", headers=b).json()["monthly_income"] == "0.00"
