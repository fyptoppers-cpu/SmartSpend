# SmartSpend AI — Master Plan

Sources: `docs/source/SRDS.pdf` (SRDS) and `docs/source/Proposal_Revised.docx` (PROP).
This file is the condensed specification. Future sessions read **this**, not the 42-page PDF, unless a detail is missing here.

---

## 1. Source precedence (when documents disagree)

1. PROP §8 "Revisions Based on Committee Feedback" (latest, committee-mandated)
2. SRDS (detailed spec: FRs, NFRs, ERD, sequence diagrams, pseudo-code §5.6)
3. PROP §6 body text (written before the revisions)
4. Decisions in §3 below (user-confirmed choices where the docs are silent)

Anything not covered by 1–4 → **stop and ask the user**. Never invent.

---

## 2. Spec digest (exact values, do not change)

**Stack (named in docs):** Flutter (Material 3, Android 8.0/API 26+) · Python 3.10+ FastAPI · Supabase PostgreSQL · Pydantic · JWT · bcrypt/Argon2 · scikit-learn models · Hugging Face Transformers (DistilBERT) · LSTM · Jupyter · Google Colab (free GPU) · VS Code / PyCharm / Android Studio · Windows dev machine.

**Categories (PROP Module 3 / §8 Point 1):** Food, Transport, Shopping, Bills, Education (ML classes) + `Other` (fallback only, D4).
**Budget tiers (SRDS FR-07, FR-24):** PROTECTED, FLEXIBLE.

**ML components (PROP §8 Points 1, 3, 4):**

| Component | Proposed model | Baselines (must be beaten) | Split / metrics |
|---|---|---|---|
| Categorization | DistilBERT fine-tuned (HF Transformers, Colab GPU) | majority class, keyword rules, TF-IDF + Logistic Regression | stratified 80/10/10 + 5-fold CV; accuracy, precision, recall, macro-F1, confusion matrix |
| Anomaly | Isolation Forest | Z-score, IQR | synthetic anomalies injected (3–5× normal); precision, recall, F1, ROC-AUC |
| Forecast | LSTM | last-month value, moving average, Linear Regression | time-based split; MAE, RMSE, MAPE |

Dataset: Kaggle `ramyapintchy/personal-finance-data`: clean (drop duplicates/missing, parse dates), map to 5 categories, aggregate weekly/monthly series. Merchant text is augmented with labelled merchant names plus noisy variants (abbreviations, typos).

**Health Score (FR-22) — D24, user decision 2026-12-11, replaces SRDS §5.6.3:**
`HS = clamp((monthIncome − monthExpense) / monthIncome × 100, 0, 100)`; monthIncome = 0 → HS = 0
- monthIncome / monthExpense = this calendar month's recorded INCOME / EXPENSE totals (soft-deleted rows excluded)
- Bands: ≥ 70 GREEN · 30 to < 70 YELLOW (shown as "Amber") · < 30 RED
- Store HS (2 dp) and an explanation in `health_score_logs` (b/s/t/a columns left NULL since migration 0003)
- *Superseded (SRDS original):* `HS = 100 × (0.35B + 0.25S + 0.20T + 0.20(1 − A))`, bands 70/40, see D20

**Simulator (FR-23, SRDS §5.6.4):**
`SafeToSpend = Balance − EmergencyReserve − UnpaidBillsBeforeNextSalary − DailyEssential × DaysToIncome`, where `DaysToIncome = max(1, days(today → next_salary_date))`.
- If amount > SafeToSpend → RED (shortfall = amount − max(0, SafeToSpend)).
- Otherwise use the projected HS: ≥ 70 GREEN, 40–69 YELLOW, < 40 RED. **(D24 changed the HS formula and bands; confirm the simulator rule with the user before Module 7.)**
- An amount exactly equal to SafeToSpend goes on to the HS check.

**Rescue Plan (FR-24, SR-05, PROP Point 2):** Use FLEXIBLE budgets with available > 0 only, sorted by available descending. Cut greedily: `cut = min(available, remaining)` until the shortfall reaches 0.
- If the FLEXIBLE total is less than the shortfall → "unrescuable"; never touch PROTECTED budgets or the reserve.
- Accept applies the cuts atomically. Decline changes nothing.
- Verify against an exhaustive search on random cases.

**Performance (PR-01..05):**

| Operation | Limit |
|---|---|
| CRUD | ≤ 1.5 s |
| Categorize + anomaly | ≤ 500 ms |
| Simulate + rescue | ≤ 1.0 s |
| Forecast / assistant | ≤ 2–3 s |
| Load | 100 concurrent users |

**Security (SR-01..05):** salted bcrypt; RBAC separating USER and ADMIN routes; every query isolated by user_id; Pydantic validation on all input; rescue plans may never deduct from PROTECTED budgets or the reserve. HTTPS (TLS 1.2+) with `Authorization: Bearer <JWT>`.

**Known endpoints from the sequence diagrams:** `POST /auth/login`, `POST /transactions/expense`, `PATCH /transactions/{id}/category`.

**Testing plan (PROP §8 Point 6) is mandatory:**
- Unit tests per module; auth tests (including cross-user isolation).
- Edge cases: zero balance, purchase = SafeToSpend, new user with no history, no bills, shortfall > Flexible total, income arriving today, month boundaries.
- Bad input: negative / zero / huge amounts, empty or very long merchant, special characters, missing fields, wrong types, duplicate submissions.
- Integration tests across Flutter ↔ FastAPI ↔ Supabase.
- Log every test as ID / input / expected / actual / pass-fail. Re-run after every fix; outputs must be deterministic.

---

## 3. Decisions (resolve conflicts and gaps; ✅ = confirmed, ⏳ = awaiting user)

| ID | Decision | Basis | Status |
|---|---|---|---|
| D1 | Database = **Supabase PostgreSQL**. "SQLite" in PROP §6(a)/(c) is treated as pre-revision text | SRDS 1.1, 2.5, 3.4.3, 5.3; PROP §7 DBMS; Point 6 | ✅ user 2026-12-08 |
| D2 | Models per §8 Point 3: DistilBERT, Isolation Forest, LSTM; classical models are baselines. Session 1 serves TF-IDF+LR behind the adapter; DistilBERT replaces it only if it beats all baselines | PROP Points 3, 4 | ✅ (doc) |
| D3 | Categories = the 5 ML classes (Food, Transport, Shopping, Bills, Education) **+ `Other`**. Default tiers: PROTECTED = Bills, Education; FLEXIBLE = Food, Transport, Shopping, Other. Users can re-tag per budget (FR-07); the admin can change defaults (FR-16) | PROP M3 vs SRDS 2.3.1 examples | ✅ user 2026-12-08 |
| D4 | `Other` is **not** a model class (`is_ml_class=false`) and the model never predicts it. It is the low-confidence fallback (SRDS T3.4): category_source=AI_FALLBACK, then the user is prompted to confirm. Users may also pick it manually. The confidence threshold is chosen on the validation set, never guessed | SRDS T3.4 | ✅ user 2026-12-08 |
| D5 | Auth is built in FastAPI (bcrypt + JWT carrying a role claim). Supabase Auth is **not** used. Flutter never talks to Supabase directly | SRDS 5.6.1, Fig 5.4, 2.1 | ✅ |
| D6 | Logout = client discards its token (Fig 5.4). Access token lives 60 minutes (the docs only say "time-limited"). Every request re-checks `is_active`, so a suspension takes effect immediately (T3.15) | SRDS Fig 5.4, T3.15 | ✅ default |
| D7 | Password: 8–72 bytes UTF-8 (72-byte limit comes from bcrypt) with at least 1 letter and 1 digit. Email is trimmed and lowercased; uniqueness is case-insensitive | SRDS 5.6.1 "password strength" (undefined) | ✅ default |
| D8 | An expense larger than the current balance is **rejected**; the balance can never go negative | SRDS Fig 5.5 "check duplicate reference and balance" | ✅ |
| D9 | Duplicate submission: `client_ref` (UUID, unique per user) → 409 | Class diagram `clientRef`, Fig 5.5, Point 6 | ✅ |
| D10 | Amount > 0, at most 2 decimal places (reject, never round), ≤ 10,000,000.00 per transaction (`MAX_TXN_AMOUNT` in config). Money is stored as NUMERIC(14,2) and handled as Python `Decimal`, never float | Point 6 "very large amounts"; the bound value is ours | ✅ default |
| D11 | "Today" uses the Asia/Karachi timezone. `tx_date` ≤ today. `next_salary_date` ≥ today, with today allowed (the "income arriving today" edge case) | T3.2, Point 6 | ✅ default |
| D12 | Schema = ERD (Fig 5.3) + class-diagram attributes + support tables that the FRs require but the ERD doesn't draw (see §4) | SRDS 5.2, 5.3, FR-09, FR-18, 5.6.6 | ✅ |
| D13 | Supabase access goes through the **Session pooler** connection string (IPv4, port 5432) using SQLAlchemy 2 + psycopg 3 + Alembic. RLS is enabled on every table with no policies, so Supabase's auto REST API exposes nothing | Supabase IPv6 direct-connection limits | ✅ |
| D14 | Separate Supabase **test** project. Tests never touch dev data | Point 6 | ✅ |
| D15 | LSTM framework = PyTorch (same framework that HF Transformers uses for DistilBERT). The docs don't name one; confirm before Module 5 | — | ⏳ later |
| D16 | AI Assistant = intent parser + parameterized read-only SQL. **No LLM and no external AI API key** (none is named in the docs) | SRDS T3.13, FR-25, 5.6.5 | ✅ |
| D17 | 30% demo runs the backend on the laptop and the app on the Android emulator (`10.0.2.2:8000`). Cleartext HTTP is allowed only in the debug manifest. HTTPS cloud deployment comes in Phase 5 | SRDS 3.4.4 | ✅ |
| D18 | Currency label "PKR" is display-only and configurable (not stated in the docs) | — | ✅ default |
| D19 | Dataset: Kaggle describes it as *synthetic*, and its columns aren't visible without logging in. Step 3.1 profiles the real file first, and the category mapping is derived from the values actually in it | PROP Point 1 | ✅ |
| D20 | Health Score inputs (FR-22). "Month" = calendar month of `clock.today()` (Asia/Karachi). (a) income = `wallet_profiles.monthly_income`. (b) monthSpend = EXPENSE total this month. (c) spent_c = this month's EXPENSE total per category, computed from transactions (not `budgets.spent_amount`); only budget rows with `month` = 1st of this month count; no rows → B = 1. (d) lastMonth = EXPENSE total of the previous calendar month. (e) predicted = mean EXPENSE total of the last 3 completed months, ignoring months before the user's first transaction; none → predicted = lastMonth (T = 1); lives in `services/health.py::predict_month_spend()` until the Step 5.3 forecaster replaces it. (f) A = anomalous / all EXPENSE txns this month (narrows "txns" in §2 to expenses). (g) every `GET /health-score` computes fresh and inserts one `health_score_logs` row. (h) B, S, T, A clamped then rounded to 4 dp; score computed from those rounded values, rounded to 2 dp (ROUND_HALF_UP); band decided on the 2-dp score. (i) `explanation.weakest` = component that lost most points (tie order budget, savings, trend, anomaly); `null` if none lost points. (j) anomalous > total_txns → ValueError | §2 HS formula; gaps the docs leave open | ✅ user 2026-12-11 · superseded by D24 |
| D21 | Savings warning colour (display only, Step 6.2): the savings part of the Health Score (dashboard card line, details savings bar + detail text) is **red** when savings_rate < 10%, **amber** 10% to < 20%, **green** ≥ 20%; no monthly income → uncoloured ("set your income"). Compared exactly on the API's 4-dp savings_rate. The score, weights and 70/40 bands are unchanged (SRDS formula); see D22 for the gauge colour | User: at 5% savings the gauge stays green (81.25) because savings is 25 of 100 points | ✅ user 2026-12-11 · superseded by D24 |
| D22 | Gauge display colour (Step 6.2): the arc colour and status word take the **more serious** of the official band (score ≥ 70 / 40–69 / < 40) and the D21 savings level. Savings < 10% → red, "Low savings"; 10% to < 20% → amber, "Savings below target"; equal severity → the band name. When savings overrides, the details screen also shows "Score band: <official band>". The score, the stored band, weights and 70/40 thresholds are unchanged; this is display only | User: a green arc next to a red savings line is contradictory (screenshot, 81.25 at 5% savings) | ✅ user 2026-12-11 · superseded by D24 |
| D23 | Delete transaction (Step 2.3): `DELETE /transactions/{id}` (USER role) soft-deletes in **one DB transaction** (wallet row locked first, then the transaction row `FOR UPDATE`): an expense adds its amount back to the balance; income takes it out and is **refused (400 INSUFFICIENT_BALANCE)** if the balance would go below 0 (D8). The row keeps every field plus `deleted_at` (migration 0002) and is excluded from the list, search, `GET /transactions/{id}`, category override, the wallet summary month totals and the Health Score (all inputs). A deleted, unknown or another user's id → 404; a second delete → 404. The deleted row's `client_ref` stays used (re-posting it → 409). Any date can be deleted. 200 body: `{transaction_id, tx_type, amount, deleted_at, current_balance}`. DELETE is never auto-retried by the app | User request 2026-12-11 | ✅ user 2026-12-11 |
| D24 | **Health Score formula replaced** (user, 2026-12-11; overrides SRDS §5.6.3, FR-22 formula, D20, D21, D22). Score = share of this month's income not yet spent: `clamp((income − expenses) / income × 100, 0, 100)`, income = 0 → 0. income / expenses = this calendar month's (Asia/Karachi) recorded INCOME / EXPENSE transaction totals, not the Profile monthly income; deleted rows excluded. Bands: ≥ 70 GREEN, 30 to < 70 amber (API code YELLOW, label "Amber"; the user's "amber below 50" left 50–70 open, resolved as amber), < 30 RED. Score 2 dp ROUND_HALF_UP; spent_pct = expenses / income × 100 (2 dp, may exceed 100; null when income = 0). Card and details show "Spent N% of income (Rs X of Rs Y)" in the band colour. The 4-part breakdown and the D21/D22 savings colours are removed. API: `{score, band, month, month_income, month_expense, left, spent_pct, messages, computed_at}`; history items `{hs_id, score, band, computed_at}` (old rows re-banded with the new thresholds). Migration 0003 makes the old component columns nullable | User: "calculate it by comparing the total income with the total expenses"; recommendations accepted, option (a) for the totals | ✅ user 2026-12-11 |
| D25 | Register full name: besides 2–100 chars and no control characters, **no decimal digit in any script** (Unicode Nd: 0-9, Urdu ۰-۹, Arabic ٠-٩) → 422 on `full_name`, message "Full name cannot contain numbers". Symbols stay allowed (`O'Brien-Khan`, `Muhammad A. Khan`; the Step 1.1 injection-text test is unchanged). Enforced in `RegisterIn` and the app's `validateName`. Login has no name field and is unchanged | User: "name of person can't be number"; chose "just block digits", keep the old test | ✅ user 2026-12-17 |
| D26 | **CORS** for the Flutter web dev run: `CORSMiddleware` with `allow_origin_regex` = setting `CORS_ORIGIN_REGEX` (default `^http://(localhost\|127\.0\.0\.1)(:\d{1,5})?$`; empty = off). Methods GET/POST/PUT/PATCH/DELETE, headers Authorization + Content-Type, **no credentials** (auth is a Bearer header). Any other origin (https, LAN IP, look-alike hosts, `null`) gets no CORS header; preflight → 400. Requests without `Origin` (Android app) unchanged. On in every env incl. Render (APP_ENV can't tell them apart) | User: Edge dev run blocked by CORS; "add the CORS fix to the backend" | ✅ user 2026-12-17 |

---

## 4. Database schema (Alembic migration `0001_init`, all created in Step 0.2)

Common rules: UUID PKs (`gen_random_uuid()`); `created_at timestamptz default now()`; money `NUMERIC(14,2)`; enums as CHECK constraints; RLS enabled on every table.

| Table | Columns (★ = from class diagram or FR text, not drawn in ERD) |
|---|---|
| users | user_id, full_name(2–100), email(unique lower), password_hash, role CHECK(USER/ADMIN), is_active, created_at, updated_at |
| wallet_profiles | profile_id, user_id UNIQUE FK, current_balance ≥0, monthly_income ≥0, next_salary_date NULL, emergency_reserve ≥0, updated_at. *safe_to_spend is derived, not stored* |
| categories | category_id SMALLINT identity, name UNIQUE, default_tier CHECK(PROTECTED/FLEXIBLE), is_active, ★is_ml_class |
| transactions | transaction_id, user_id FK, tx_type CHECK(INCOME/EXPENSE), merchant(1–100), amount >0, category_id FK NULL(income), ★category_source CHECK(USER/AI/AI_FALLBACK), is_manual_override, ★ai_confidence NULL, is_anomaly, ★anomaly_score NULL, tx_date, ★client_ref UUID, created_at; UNIQUE(user_id, client_ref); INDEX(user_id, tx_date DESC) |
| budgets | budget_id, user_id FK, category_id FK, ★month DATE (1st of month), tier, limit_amount ≥0, spent_amount ≥0; UNIQUE(user_id, category_id, month). *available is derived* |
| bills | bill_id, user_id FK, title, amount >0, due_date, ★recurrence CHECK(NONE/MONTHLY), is_paid, ★paid_at |
| health_score_logs | hs_id, user_id FK, score_value, b_score, s_score, t_score, a_score, explanation JSONB, computed_at |
| rescue_plans | plan_id, user_id FK, ★purchase_merchant, proposed_amount, ★purchase_category_id, shortfall, status CHECK(PROPOSED/ACCEPTED/DECLINED), created_at, ★resolved_at |
| ★rescue_plan_items | item_id, plan_id FK CASCADE, category_id, cut_amount >0 |
| ★category_overrides | override_id, transaction_id FK, user_id, old_category_id, new_category_id, model_name, ai_confidence, created_at (FR-09) |
| ★admin_audit_logs | audit_id, admin_id, action, target_user_id, details JSONB, created_at (§5.6.6) |
| ★ai_service_config | service_name PK (categorization/anomaly/forecasting/assistant), active_adapter, updated_by, updated_at (FR-18) |

Seed: the 5 ML categories (`is_ml_class=true`) + `Other` (`is_ml_class=false`, FLEXIBLE) with the D3 tiers; 1 admin from `.env` via `scripts/seed_admin.py`.

---

## 5. Module breakdown and full roadmap

Owners follow PROP §6(c): **K** = Kafayat (AI/decision logic), **H** = Hamza (Flutter/API/DB).
Every step ends with a usable, visible deliverable, real tests, a test log, updated TRACK and HANDOFF files, and then a **STOP to ask the user**.

### SESSION 1 — 30% committee demo (12 steps)

**M0 Foundation**
- **U.1 UI screens first (H, user's request).** Flutter screens with sample data in the canvas design: Welcome, Dashboard, Transactions (search, filters, tag override sheet), Simulator (Green/Yellow/Red demo + Rescue Plan), 5-tab nav. Code in `mobile/lib/`; guide `docs/guides/STEP_U1_UI_SCREENS.md`; manual tests in `docs/test_logs/step_U1.md`.
- **0.1 Environment ready (user, ONBOARDING.md).** Done when: `flutter doctor` shows no errors for Android; Python 3.11, git, and claude are present; both Supabase projects exist with connection strings in `.env`.
- **0.2 Connect the 3 layers (H, done by hand by the user; guide `docs/guides/STEP_0.2_CONNECT.md`).**
  - Backend: `app/config.py`, `app/db.py`, `app/main.py` with `/health` running `SELECT now()` (200, or 503 when the DB is down).
  - Flutter: a connection-check screen calling `/health` (`10.0.2.2`; cleartext allowed in the debug manifest only).
  - Tests: T0.2-01..11 run manually (backend down, wrong password, missing env, localhost vs 10.0.2.2, airplane mode).
- **0.3 Schema + app shell (H, Claude Code).**
  - Restructure the backend into the CLAUDE.md layout (core/, routers/, services/). Alembic `0001_init` (PLAN §4) applied to dev and test; categories seeded.
  - Flutter M3 5-tab bottom nav from SRDS 3.4.1 (Dashboard, Transactions, Simulator, Analytics, Assistant) as placeholders; the connection status moves to a banner.
  - Tests (automated): pytest `/health` against the test DB; migration up-down-up; every table has RLS enabled; check constraints reject bad rows via raw SQL; Flutter widget test of the tab shell.

**M1 Authentication & User Management (FR-01, 02, 03, 14; SR-01, 02, 04)**
- **1.1 Auth API (H, usable in Swagger `/docs`).**
  - `POST /auth/register` returns a token and auto-creates `wallet_profile`; `POST /auth/login`; `GET /auth/me`.
  - RBAC dependencies `require_user` and `require_admin`; `GET /admin/users` (read-only) proves RBAC; seed-admin script.
  - Tests: duplicate email with different case or whitespace; invalid email forms; password 7 chars, 72-byte vs 73-byte UTF-8 (Urdu characters), no digit; SQL-injection strings in fields; 10 KB name; missing or extra fields, wrong JSON types; wrong password and unknown email give the same generic 401; expired, tampered, `alg=none`, and other-secret tokens; USER → `/admin/users` = 403; suspended user is blocked on login **and** on an already-issued token; plaintext password never appears in the DB.
- **1.2 Financial profile API (H).** `GET/PUT /profile` for income, next salary date, reserve.
  - Tests: negative / zero / 3-decimal / huge values, past date, today, Feb-29 and other invalid dates, string numbers, null fields, another user's profile unreachable.
- **1.3 Flutter auth screens (H).**
  - Login, Register, Profile Settings (forced on first login), Logout; token stored in `flutter_secure_storage` (Fig 5.4); session restored on restart; a 401 anywhere returns to Login.
  - ADMIN role → Admin Users list (read-only); USER role never sees it.
  - Tests: widget tests for every form validator; `integration_test` on the emulator against the real backend + test DB; manual device checklist that the user runs.

**M2 Digital Wallet & Transactions (FR-04, 05, 06; SR-03)**
- **2.1 Wallet API (H).**
  - `POST /transactions/income`, `POST /transactions/expense` (manual category in this step), `GET /wallet/summary`.
  - `GET /transactions` with search, type, category, date range, and pagination; `GET /categories`.
  - Atomic balance update with `SELECT … FOR UPDATE`.
  - Tests: Point 6 bad-input list; expense = balance (balance becomes 0, OK) and balance + 0.01 (rejected); zero-balance user; same `client_ref` twice → 409; 20 parallel expenses so the final balance is exact and never negative; future date; Dec 31 → Jan 1 boundary; emoji/Urdu/`'; DROP TABLE` merchants stored verbatim; inactive category rejected; user B cannot read or modify A's transactions (404).
- **2.2 Flutter wallet (H).** Dashboard balance card (Safe-to-Spend tile marked "available after M7"); Add Income; Add Expense; Transactions list with search and filters, pull-to-refresh, empty state; double-tap submit guard (`client_ref`).
  - Tests: widget, integration on the emulator, manual checklist.

**M3 AI Expense Categorization (FR-19, FR-09, PR-02)**
- **3.1 Dataset prep (K, Jupyter).** User downloads the Kaggle CSV to `ml/data/raw/`.
  - `01_data_profile.ipynb`: real columns, row count, nulls, duplicates, category distribution → `docs/ml_reports/dataset_profile.md` (numbers produced by code only).
  - Cleaning; mapping table from actual dataset categories to the 5 classes (unmapped rows are dropped and the count is reported).
  - `ml/data/merchants/merchant_labels.csv`: real merchant/brand names, **team-verified**, plus programmatic noise (abbreviation, typo, casing, suffix like "PVT LTD", "*1234").
  - Stratified 80/10/10 split with seed 42; test set frozen with a SHA-256 hash recorded.
- **3.2 Baselines (K).**
  - Majority class, keyword rules, TF-IDF (word + char n-grams) + Logistic Regression; 5-fold CV on train+val; final metrics on the test set; confusion-matrix PNG.
  - Artifact `ml/models/categorizer_tfidf_lr_v1.joblib` + `metadata.json` (classes, metrics, threshold, library versions, data hash) → `docs/ml_reports/categorization_baselines.md`.
  - Confidence threshold chosen on the **validation** set (D4).
- **3.3 Integration (K + H).**
  - `app/ai/base.py` `AIServiceAdapter` ABC; `CategorizationAdapter` implementations: `TfidfLrAdapter` and `KeywordAdapter` (fallback); adapter chosen from `ai_service_config`.
  - Expense without a category → prediction + confidence; low confidence → fallback + `needs_confirmation`.
  - `PATCH /transactions/{id}/category` writes to `category_overrides` (FR-09).
  - Flutter: "Let AI decide" option, AI chip with confidence, confirm dialog, tap-to-override sheet.
  - Tests: latency p95 < 500 ms over the real test-set rows; empty-after-trim, digits-only, Roman-Urdu, 100-char, and unseen merchants; override to an invalid or inactive category; override on another user's transaction; model file missing → server still starts with the keyword fallback and logs a warning.

**Session 1 demo script (committee):**
1. Register.
2. Profile setup.
3. Add income.
4. Add expense "KFC Gulberg" (AI → Food).
5. Override a category.
6. Search history.
7. Duplicate tap blocked.
8. Admin login shows the user list, while the USER gets 403.
9. Supabase table view matching the ERD.
10. Notebook metrics vs baselines.
11. Test logs.

### SESSION 2+ — remaining 70% (21 steps)

| Phase | Step | Deliverable | Owner |
|---|---|---|---|
| 2 | 3.4 | Fine-tune DistilBERT on Colab and compare with baselines on the same frozen test set; swap the adapter only if it wins (FR-18 switch) | K |
| 2 | B.1 / B.2 | Budgets (monthly, PROTECTED/FLEXIBLE) + Bills (add / edit / mark paid, recurring) API → UI (FR-07, 08) | H |
| 2 | 4.1 / 4.2 | Anomaly: features + injected anomalies, Isolation Forest vs Z-score/IQR → adapter + cold-start statistical fallback + badges (FR-20) | K |
| 2 | 5.1 / 5.2 / 5.3 | Forecast: series + baselines → LSTM on Colab (time split) → adapter + moving-average fallback + Analytics screen (FR-21) | K |
| 3 | 6.1 / 6.2 | Health Score engine + log + explanations + weight-sensitivity test → dashboard gauge + details screen (FR-10, 22) | K / H |
| 3 | 7.1 / 7.2 | Safe-to-Spend + decision engine (non-destructive) → Simulator UI cards (FR-11, 23) | K / H |
| 3 | 8.1 / 8.2 | Greedy rescue + exhaustive-search check + atomic accept/decline → action sheet (FR-12, 24; SR-05) | K / H |
| 4 | 9.1 / 9.2 | Assistant intent parser + scoped read-only SQL → chat UI (FR-13, 25) | K / H |
| 4 | 10.1 / 10.2 / 10.3 | Admin: suspend/activate + audit log; category CRUD; analytics + AI health + adapter switch (FR-15–18) | H |
| 5 | 11.1 / 11.2 | Full integration and performance tests (PR-01..05) → HTTPS cloud deploy, final docs | H + K |

---

## 6. API conventions

- Error body: `{"error": {"code": "INSUFFICIENT_BALANCE", "message": "Human readable", "fields": {"amount": "..."}}}`.
- Status codes: 400 rule violation · 401 bad or missing token · 403 role · 404 not found **or not yours** (never reveal another user's IDs) · 409 duplicate · 422 schema validation.
- `user_id` always comes from the JWT, never from the path or body.
