"""D26: CORS lets the Flutter web dev build (http://localhost:<port>) call the API, and nothing else."""
import pytest

from conftest import PASSWORD

ACAO = "access-control-allow-origin"


@pytest.fixture(autouse=True)
def clean_db():
    """Overrides the DB-wiping autouse fixture in conftest.py: no test here writes to the DB."""
    yield


def preflight(client, origin, method="POST", headers="authorization,content-type"):
    return client.options("/auth/register", headers={
        "Origin": origin, "Access-Control-Request-Method": method, "Access-Control-Request-Headers": headers})


@pytest.mark.parametrize("origin", ["http://localhost:54970", "http://127.0.0.1:8080", "http://localhost"])
def test_preflight_from_localhost_allowed(client, origin):
    r = preflight(client, origin)
    assert r.status_code == 200
    assert r.headers[ACAO] == origin
    allowed = r.headers["access-control-allow-headers"].lower()
    assert "authorization" in allowed and "content-type" in allowed
    assert "access-control-allow-credentials" not in r.headers


@pytest.mark.parametrize("method", ["GET", "POST", "PUT", "PATCH", "DELETE"])
def test_preflight_methods_the_app_uses(client, method):
    r = preflight(client, "http://localhost:54970", method=method)
    assert r.status_code == 200 and method in r.headers["access-control-allow-methods"]


@pytest.mark.parametrize("origin", [
    "https://evil.example.com",
    "http://localhost.evil.com",      # suffix trick
    "http://evil.com/http://localhost",
    "https://localhost:54970",        # https is not the dev server
    "http://192.168.1.10:54970",      # LAN IP
    "http://localhost:abc",
    "null",
])
def test_preflight_from_other_origins_refused(client, origin):
    r = preflight(client, origin)
    assert r.status_code == 400
    assert ACAO not in r.headers


def test_preflight_unlisted_header_refused(client):
    r = preflight(client, "http://localhost:54970", headers="x-evil")
    assert r.status_code == 400


def test_error_responses_carry_header_for_localhost(client):
    # 422 from validation (D25 name rule) and 401 with no token: the browser must be able to read the error body
    r = client.post("/auth/register", headers={"Origin": "http://localhost:54970"},
                    json={"full_name": "Ali 2", "email": "cors@example.com", "password": PASSWORD})
    assert r.status_code == 422 and r.headers[ACAO] == "http://localhost:54970"
    assert "full_name" in r.json()["error"]["fields"]
    r = client.get("/auth/me", headers={"Origin": "http://localhost:54970"})
    assert r.status_code == 401 and r.headers[ACAO] == "http://localhost:54970"


def test_health_get_from_localhost(client):
    r = client.get("/health", headers={"Origin": "http://127.0.0.1:61000"})
    assert r.status_code == 200 and r.headers[ACAO] == "http://127.0.0.1:61000"


def test_other_origin_gets_no_header(client):
    r = client.get("/auth/me", headers={"Origin": "https://evil.example.com"})
    assert r.status_code == 401 and ACAO not in r.headers


def test_no_origin_no_header(client):
    # the Android app sends no Origin: unchanged behaviour
    r = client.get("/auth/me")
    assert r.status_code == 401 and ACAO not in r.headers
