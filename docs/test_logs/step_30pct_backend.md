# Test log: backend automated suite (pytest on the Supabase TEST project)
Date: 2026-12-09 · Command: `pytest -q` (in backend, venv active) · Python 3.11.9, pytest 9.2.0, Windows 11
Database: Supabase TEST project only (`conftest.py` sets `APP_ENV=test` and refuses to run if TEST_DATABASE_URL equals DATABASE_URL). Both projects: Alembic `0001_init`, 12 tables, RLS on all 12, 6 categories.

| File | What it covers | Result |
|---|---|---|
| tests/test_auth.py | register/login, email case, password bytes (incl. Urdu), field validation, injection text, token attacks (expired, wrong secret, alg=none, tampered), RBAC 403, suspension on live token | 35 passed |
| tests/test_profile.py | income/reserve/salary date rules, NaN/Infinity/3 decimals, invalid dates, isolation | 18 passed |
| tests/test_wallet.py | income/expense, balance edge (= balance, +0.01), zero balance, bad amounts/merchants, verbatim special text, duplicate client_ref, future/invalid dates, inactive category, cross-user 404, search wildcards, month boundary, pagination, 12 parallel expenses | 39 passed |
| tests/test_categorization.py | AI category, Other fallback + confirmation, override log, validation, disabled category, missing/corrupt model fallback, preview endpoint, p95 latency < 500 ms | 12 passed, 1 skipped |

## Runs
1. `pytest tests/test_auth.py tests/test_profile.py tests/test_wallet.py -v`
   Summary line: `92 passed, 3 warnings in 793.37s (0:13:13)`
2. Full suite `pytest -q`
   Summary line: `104 passed, 1 skipped, 3 warnings in 895.90s (0:14:55)`

Failures: none. Code fixes made: none (no test or app code changed).

Skipped (1): `test_trained_model_latency_p95_under_500ms`. The test skips itself while `ml/models/categorizer_tfidf_lr_v1.joblib` is missing ("Train the model first"). It runs after RUN_30_PERCENT.md §3 (train the categorizer); re-run then.

Warnings (3, not failures): Starlette says `httpx` with TestClient is deprecated; FastAPI `on_event("startup")` is deprecated (`app/main.py:22`) in favour of lifespan handlers.

Note: about 8.5 s per test, because the Supabase projects are in ap-southeast-2 (Sydney) and each test wipes and re-creates rows over the network.

**Update 2026-12-11:** the categorizer was retrained on the laptop (docs/test_logs/step_3.2_laptop_retrain.md); `test_trained_model_latency_p95_under_500ms` now runs and passes (13 passed in tests/test_categorization.py, twice).
