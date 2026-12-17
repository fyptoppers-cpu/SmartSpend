"""Step 1.1: FR-01, FR-02, FR-14, SR-01, SR-02 + SRDS T3.1/T3.15 alternate flows."""
from datetime import datetime, timedelta, timezone

import jwt
import pytest
from sqlalchemy import text

from app.core.config import settings
from app.core.db import SessionLocal, engine
from tests.conftest import PASSWORD, make_admin, register


def test_register_returns_token_and_creates_wallet(client):
    r = client.post("/auth/register", json={"full_name": "  Ayesha Khan ", "email": " Ayesha.Khan@Example.COM ",
                                            "password": PASSWORD})
    assert r.status_code == 201
    body = r.json()
    assert body["user"]["email"] == "ayesha.khan@example.com"
    assert body["user"]["full_name"] == "Ayesha Khan"
    assert body["user"]["role"] == "USER" and body["user"]["profile_complete"] is False
    assert "password_hash" not in str(body)
    headers = {"Authorization": f"Bearer {body['access_token']}"}
    assert client.get("/wallet/summary", headers=headers).json()["current_balance"] == "0.00"


def test_password_stored_hashed_not_plaintext(client):
    register(client)
    with engine.connect() as c:
        stored = c.execute(text("SELECT password_hash FROM users")).scalar_one()
    assert PASSWORD not in stored and stored.startswith("$2")


@pytest.mark.parametrize("email", ["AYESHA.KHAN@example.com", " ayesha.khan@EXAMPLE.com "])
def test_duplicate_email_any_case_rejected(client, email):
    register(client)
    r = client.post("/auth/register", json={"full_name": "Other", "email": email, "password": PASSWORD})
    assert r.status_code == 409 and r.json()["error"]["code"] == "EMAIL_TAKEN"


@pytest.mark.parametrize("email", ["", "plainaddress", "a@", "@example.com", "a b@example.com", "a@@example.com"])
def test_invalid_email_rejected(client, email):
    r = client.post("/auth/register", json={"full_name": "Ali Raza", "email": email, "password": PASSWORD})
    assert r.status_code == 422 and "email" in r.json()["error"]["fields"]


@pytest.mark.parametrize("password,reason", [
    ("Abc1234", "7 chars"),
    ("abcdefgh", "no digit"),
    ("12345678", "no letter"),
    ("a1" + "x" * 71, "73 ASCII bytes"),
    ("پاکستان" * 5 + "1", "Urdu letters: 36 characters = 71 bytes, valid"),
])
def test_weak_or_too_long_passwords(client, password, reason):
    r = client.post("/auth/register", json={"full_name": "Ali Raza", "email": "ali@example.com", "password": password})
    size = len(password.encode())
    if size <= 72 and size >= 8 and any(c.isdigit() for c in password) and any(c.isalpha() for c in password):
        assert r.status_code == 201, reason
    else:
        assert r.status_code == 422, reason


def test_password_exactly_72_bytes_ok_73_rejected(client):
    ok = "a1" + "b" * 70  # 72 bytes
    r = client.post("/auth/register", json={"full_name": "Ali Raza", "email": "a72@example.com", "password": ok})
    assert r.status_code == 201
    urdu = "ب" * 36 + "1"  # 36*2 + 1 = 73 bytes though only 37 characters
    r = client.post("/auth/register", json={"full_name": "Ali Raza", "email": "a73@example.com", "password": urdu})
    assert r.status_code == 422


@pytest.mark.parametrize("payload,field", [
    ({"email": "x@example.com", "password": PASSWORD}, "full_name"),
    ({"full_name": "Ali", "password": PASSWORD}, "email"),
    ({"full_name": "Ali", "email": "x@example.com"}, "password"),
    ({"full_name": 12345, "email": "x@example.com", "password": PASSWORD}, "full_name"),
    ({"full_name": " ", "email": "x@example.com", "password": PASSWORD}, "full_name"),
    ({"full_name": "A" * 101, "email": "x@example.com", "password": PASSWORD}, "full_name"),
    ({"full_name": "Ali\x00Raza", "email": "x@example.com", "password": PASSWORD}, "full_name"),
    ({"full_name": "Ali", "email": "x@example.com", "password": PASSWORD, "role": "ADMIN"}, "role"),
])
def test_register_bad_fields(client, payload, field):
    r = client.post("/auth/register", json=payload)
    assert r.status_code == 422
    assert field in r.json()["error"]["fields"]


def test_role_cannot_be_self_assigned_and_injection_text_is_plain_data(client):
    r = client.post("/auth/register", json={"full_name": "Robert'); DROP TABLE users;--",
                                            "email": "bobby@example.com", "password": PASSWORD})
    assert r.status_code == 201 and r.json()["user"]["role"] == "USER"
    with engine.connect() as c:
        assert c.execute(text("SELECT count(*) FROM users")).scalar_one() == 1


@pytest.mark.parametrize("name", [
    "12345",            # only digits
    "Ali Raza 2",       # trailing digit
    "4li Raza",         # leading digit
    "Ayesha 0 Khan",    # zero in the middle
    "علی رضا ۱۲",       # Urdu (Extended Arabic-Indic) digits
    "علی ٣",            # Arabic-Indic digit
    "  99  ",           # digits wrapped in spaces
])
def test_register_name_with_digits_rejected(client, name):
    r = client.post("/auth/register", json={"full_name": name, "email": "digits@example.com", "password": PASSWORD})
    assert r.status_code == 422
    assert "full_name" in r.json()["error"]["fields"]
    with engine.connect() as c:
        assert c.execute(text("SELECT count(*) FROM users")).scalar_one() == 0


@pytest.mark.parametrize("name", ["O'Brien-Khan", "Muhammad A. Khan", "Zainab (Zee)", "Li"])
def test_register_name_symbols_without_digits_accepted(client, name):
    r = client.post("/auth/register", json={"full_name": name, "email": "sym@example.com", "password": PASSWORD})
    assert r.status_code == 201 and r.json()["user"]["full_name"] == name


def test_unicode_name_kept(client):
    r = client.post("/auth/register", json={"full_name": "عائشہ خان", "email": "urdu@example.com", "password": PASSWORD})
    assert r.status_code == 201 and r.json()["user"]["full_name"] == "عائشہ خان"


def test_login_ok_case_insensitive(client):
    register(client)
    r = client.post("/auth/login", json={"email": "AYESHA.KHAN@example.com", "password": PASSWORD})
    assert r.status_code == 200 and r.json()["token_type"] == "bearer"


def test_wrong_password_and_unknown_email_give_same_error(client):
    register(client)
    a = client.post("/auth/login", json={"email": "ayesha.khan@example.com", "password": "Wrong2026"})
    b = client.post("/auth/login", json={"email": "nobody@example.com", "password": PASSWORD})
    assert a.status_code == b.status_code == 401
    assert a.json() == b.json()


def test_login_password_over_72_bytes_does_not_match_truncated(client):
    register(client, password="a1" + "b" * 70)
    r = client.post("/auth/login", json={"email": "ayesha.khan@example.com", "password": "a1" + "b" * 70 + "EXTRA"})
    assert r.status_code == 401


def _forge(payload, secret=None, alg="HS256"):
    return jwt.encode(payload, secret or settings.jwt_secret, algorithm=alg)


def test_token_attacks_rejected(client):
    headers = register(client)
    sub = client.get("/auth/me", headers=headers).json()["user_id"]
    now = datetime.now(timezone.utc)
    expired = _forge({"sub": sub, "role": "USER", "iat": now - timedelta(hours=2), "exp": now - timedelta(hours=1)})
    other_secret = _forge({"sub": sub, "role": "ADMIN", "iat": now, "exp": now + timedelta(hours=1)}, secret="x" * 64)
    none_alg = jwt.encode({"sub": sub, "role": "ADMIN", "iat": now, "exp": now + timedelta(hours=1)}, None, algorithm="none")
    good = headers["Authorization"].split()[1]
    tampered = good[:-3] + ("aaa" if not good.endswith("aaa") else "bbb")
    for token in [expired, other_secret, none_alg, tampered, "not-a-jwt", ""]:
        r = client.get("/auth/me", headers={"Authorization": f"Bearer {token}"})
        assert r.status_code == 401, token
    assert client.get("/auth/me").status_code == 401


def test_user_cannot_reach_admin_routes(client):
    headers = register(client)
    assert client.get("/admin/users", headers=headers).status_code == 403
    assert client.get("/admin/stats", headers=headers).status_code == 403


def test_admin_lists_users_and_cannot_use_wallet(client):
    register(client)
    admin = make_admin(client)
    r = client.get("/admin/users?q=ayesha", headers=admin)
    assert r.status_code == 200 and len(r.json()) == 1
    assert "password_hash" not in r.text
    assert client.get("/wallet/summary", headers=admin).status_code == 403


def test_admin_search_wildcards_are_literal(client):
    register(client)
    admin = make_admin(client)
    assert client.get("/admin/users?q=%25", headers=admin).json() == []  # "%" must not match everyone


def test_suspended_user_blocked_on_login_and_existing_token(client):
    headers = register(client)
    with SessionLocal() as db:
        db.execute(text("UPDATE users SET is_active = false"))
        db.commit()
    assert client.get("/auth/me", headers=headers).status_code == 403
    r = client.post("/auth/login", json={"email": "ayesha.khan@example.com", "password": PASSWORD})
    assert r.status_code == 403 and r.json()["error"]["code"] == "ACCOUNT_SUSPENDED"


def test_token_for_deleted_user_rejected(client):
    headers = register(client)
    with engine.begin() as c:
        c.execute(text("DELETE FROM users"))
    assert client.get("/auth/me", headers=headers).status_code == 401
