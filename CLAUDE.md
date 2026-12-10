# CLAUDE.md — SmartSpend AI (FYP, COMSATS Wah)

A simulated digital wallet with AI spending coaching: Flutter app → FastAPI → Supabase PostgreSQL.
Spec: `PLAN.md` (condensed, authoritative). Originals: `docs/source/`.

## 0. Every session starts like this
1. Read `SESSION_HANDOFF.md`, then `CLAUDE.md`. Open `PLAN.md` only for the section you need.
2. Work on the step marked **NEXT** and nothing else.
3. Do not re-read the source PDF or DOCX unless PLAN.md lacks the detail.

## 1. Step workflow (mandatory)
1. Restate the step's scope and acceptance tests from PLAN.md §5 in 3–5 lines.
2. Build it.
3. Write the tests (see §4) and run them.
4. Fix code, never the tests, until they pass. If a test reveals ambiguous behavior, **stop and ask**.
5. Write `docs/test_logs/step_X.Y.md` with one row per test: `ID | Input | Expected | Actual | Pass/Fail`.
6. Tick the step in `TRACK.md`. Rewrite `SESSION_HANDOFF.md` (keep it under 40 lines).
7. Tell the user how to run and see the deliverable (exact commands and taps).
8. **STOP. Ask "Proceed to Step X.Y?" Never start the next step without an explicit yes.**

## 2. Locked stack — use only these
| Layer | Allowed |
|---|---|
| Named in docs | Flutter (Material 3, minSdk 26), FastAPI, Python 3.11 (SRDS: 3.10+), Pydantic v2, JWT, bcrypt, Supabase PostgreSQL, scikit-learn, HF Transformers (DistilBERT), LSTM, Jupyter, Colab |
| Backend plumbing | uvicorn, pydantic-settings, SQLAlchemy 2, psycopg[binary] 3, alembic, bcrypt, PyJWT, email-validator, pytest, httpx |
| ML plumbing | pandas, numpy, joblib, matplotlib; later torch (D15) |
| Flutter plumbing | http, provider, flutter_secure_storage, intl, google_fonts (Space Grotesk + Inter; bundle as assets in 0.3 for offline tests); later fl_chart; built-in flutter_test and integration_test |

Need anything else? Ask first, and give the reason.

## 3. DO
- Keep the layers: `routers/` (HTTP only) → `services/` (business logic, DB transactions) → `models/` and `schemas/`. Engines (health score, simulator, rescue) are pure functions with no I/O.
- Put every AI model behind `app/ai/base.py::AIServiceAdapter`. Pick the active adapter from `ai_service_config`. Every adapter needs a deterministic fallback.
- Take `user_id` **only** from the verified JWT. Filter every query by it. Return 404 for another user's records.
- Handle money as `Decimal` with NUMERIC(14,2). Reject more than 2 decimal places.
- Change balances only inside one DB transaction with `SELECT … FOR UPDATE`.
- Validate every request with Pydantic: string lengths, `gt=0`, `extra="forbid"`.
- Use the single error format in PLAN.md §6.
- Use parameterized SQL only (ORM or `text()` with bind params).
- Use the Asia/Karachi timezone for "today" (helper `app/core/clock.py`, mockable in tests).
- Make schema changes only through a new Alembic migration, with RLS enabled on any new table.
- Set seeds everywhere in ML (42). Freeze the test split. Record data hashes and library versions in model metadata.
- Put secrets in `backend/.env` only. Commit `.env.example` with placeholders.

## 4. Testing rules (from PROP §8 Point 6, plus the user's demand)
- **No happy-path-only suites.** Every endpoint needs: 1 normal case, then boundary, invalid-type, missing-field, auth (no token / bad token / wrong role), cross-user isolation, and duplicate cases.
- Derive cases from SRDS alternate flows (tables T3.1–T3.16) and the Point 6 edge list in PLAN.md §2. Do not invent behavior that the spec doesn't state; ask instead.
- Integration tests run against the **real** FastAPI app and the **Supabase test project** (`TEST_DATABASE_URL`). No DB mocks. Truncate tables between tests.
- Use realistic data: merchant strings taken from the Kaggle dataset or `merchant_labels.csv`, PKR-scale amounts, real calendar edges (Feb 29 2028, Dec 31 → Jan 1).
- ML metrics come **only** from code run on the frozen held-out test set. Never type a number by hand. Never tune on the test set.
- A model is accepted only if it beats all of its baselines (PROP Point 4).
- Tests must be deterministic: run twice, same result.

## 5. DON'T
- Don't use SQLite, Supabase Auth, or the Supabase client SDK in Flutter. Flutter talks to FastAPI only.
- Don't call any LLM or external AI API (OpenAI, Anthropic, Gemini). None is in the spec (D16).
- Don't connect to real banks, move real money, or give investment or tax advice (SRDS 2.2).
- Don't change the Health Score formula or its 70/30 bands (D24, user decision 2026-12-11; replaced the SRDS 4-part formula), the SafeToSpend formula, or the greedy order.
- Don't ever let a rescue plan touch PROTECTED budgets or the emergency reserve (SR-05).
- Don't call an anomaly "fraud" in the UI. Use "Unusual transaction" (PROP M4).
- Don't store plaintext passwords or log passwords or tokens. Don't return `password_hash` in any response.
- Don't use float for money, `SELECT *` in the API layer, or string-built SQL.
- Don't edit a passing test to accommodate new code, or a failing test to make it pass.
- Don't commit `.env`, `ml/data/raw/`, model binaries over 50 MB, or `docs/source/` if the repo is public.
- Don't do the work of more than one step per turn, and don't do refactors that weren't asked for.

## 6. Repo map
```
smartspend-ai/
  CLAUDE.md  PLAN.md  TRACK.md  SESSION_HANDOFF.md  ONBOARDING.md
  docs/source/        SRDS.pdf, Proposal_Revised.docx
  docs/test_logs/     step_X.Y.md
  docs/ml_reports/    dataset_profile.md, categorization_baselines.md
  backend/  app/{main.py,core/,models/,schemas/,routers/,services/,ai/}  alembic/  scripts/  tests/  requirements.txt  .env.example
  ml/       notebooks/  src/  data/{raw/,processed/,merchants/}  models/
  mobile/   (Flutter project smartspend_mobile)
```

## 7. Commands (Windows PowerShell)
```powershell
# backend
cd backend; .\.venv\Scripts\Activate.ps1
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000   # Swagger: http://localhost:8000/docs
alembic upgrade head                                        # dev DB
$env:APP_ENV="test"; alembic upgrade head                   # test DB
pytest -q
# mobile (emulator running)
cd mobile; flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
flutter test; flutter test integration_test
# ml
cd ml; jupyter notebook
```
