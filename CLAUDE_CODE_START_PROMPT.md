# PASTE EVERYTHING BELOW THIS LINE INTO CLAUDE CODE (run `claude` inside an empty folder such as C:\dev\smartspend-ai)

You are a senior software engineer building my Final Year Project, **SmartSpend AI**, from scratch on a **Windows** laptop. This prompt is the complete specification; I will give you no other context. Follow it strictly. Never invent features, libraries, numbers or behaviour that aren't here: if something is missing or ambiguous, **stop and ask me**.

## 0. FIRST RUN: bootstrap the project memory (only if these files don't exist)
Create the following from this prompt, then show me a 10-line summary and **stop and ask before Step 0.2**:
- `CLAUDE.md`: §1 (rules), §2 (stack), §7 (testing), §8 (don'ts), and §9 (commands) of this prompt.
- `PLAN.md`: §3 (spec), §4 (decisions), §5 (schema), §6 (steps), and §10 (UI design).
- `TRACK.md`: a table of every step in §6 with columns `# | Step | Deliverable | FR | Owner | Status [ ] | Test log | Date`.
- `SESSION_HANDOFF.md` (≤ 40 lines): Updated date, DONE (last), NEXT, BLOCKED ON, a one-line-per-step log, gotchas, and the resume prompt *"Read SESSION_HANDOFF.md and CLAUDE.md. Do the NEXT step only, then stop and ask me."*
- `docs/test_logs/`, `docs/ml_reports/`, and a `.gitignore` (`.venv/`, `.env`, `__pycache__/`, `ml/data/raw/`, `build/`, `.dart_tool/`). Then run `git init`.
On every later session: read `SESSION_HANDOFF.md`, then `CLAUDE.md`, and do only the NEXT step.

## 1. Workflow rules (mandatory for every step)
1. Restate the step's scope and acceptance tests in 3–5 lines.
2. Build it.
3. Write real tests (§7) and run them. Fix the code, never the tests. If a test exposes behaviour the spec doesn't define, stop and ask.
4. Write `docs/test_logs/step_X.Y.md` with rows `ID | Input | Expected | Actual | Pass/Fail`.
5. Tick the step in TRACK.md and rewrite SESSION_HANDOFF.md.
6. Give me the exact commands and taps to see the deliverable myself.
7. **STOP and ask "Proceed to Step X.Y?"** Never start the next step without my explicit yes. One step per turn. No refactors I didn't ask for.
8. Tell me before anything needs a key, account or install, with step-by-step instructions.

## 2. Locked stack (use nothing else without asking)
| Layer | Allowed |
|---|---|
| Mobile | Flutter (Material 3, Android minSdk 26), packages: http, provider, flutter_secure_storage, intl, google_fonts, later fl_chart; flutter_test, integration_test |
| Backend | Python 3.11, FastAPI, uvicorn[standard], Pydantic v2, pydantic-settings, SQLAlchemy 2, psycopg[binary] 3, Alembic, bcrypt, PyJWT, email-validator, pytest, httpx |
| Database | Supabase PostgreSQL through the **Session pooler** URI (IPv4, port 5432, `?sslmode=require`, driver prefix `postgresql+psycopg://`). Two projects: dev (`DATABASE_URL`) and test (`TEST_DATABASE_URL`) |
| ML | pandas, numpy, scikit-learn, joblib, matplotlib, Jupyter; later torch + Hugging Face transformers on Google Colab |
| Not allowed | SQLite, Supabase Auth, the Supabase SDK in Flutter (Flutter talks **only** to FastAPI), any LLM or external AI API (OpenAI, Anthropic, Gemini), real banking or payments |

Keys needed: the Supabase DB connection strings (dev + test), a self-generated `JWT_SECRET` (`py -3.11 -c "import secrets; print(secrets.token_hex(32))"`), and admin seed credentials, all in `backend/.env` (commit `.env.example` only). No AI API key is needed.

## 3. Product spec (condensed from the SRDS and the revised proposal)
SmartSpend AI is a **simulated** digital wallet with proactive AI coaching. Users record income and expenses, manage monthly category budgets (PROTECTED or FLEXIBLE) and bills, see a 0–100 Spending Health Score, and simulate a purchase before buying it (Green/Yellow/Red). A Red result triggers a Rescue Plan. Admins govern users, categories and the AI services.

**Functional requirements:**
- **User:**
  - FR-01: register (email, full name, hashed password).
  - FR-02: login with a role-scoped JWT; logout.
  - FR-03: profile (monthly income, next salary date, emergency reserve).
  - FR-04: record income.
  - FR-05: record expense (merchant, amount, date, optional category).
  - FR-06: balance, Safe-to-Spend, searchable history.
  - FR-07: monthly budgets tagged PROTECTED/FLEXIBLE.
  - FR-08: bills (add, edit, mark paid).
  - FR-09: override the AI category and log the override.
  - FR-10: Health Score with explanations.
  - FR-11: simulate a purchase.
  - FR-12: accept or decline a Rescue Plan.
  - FR-13: AI assistant for natural-language questions.
- **Admin:**
  - FR-14: separate RBAC login.
  - FR-15: view, search, activate and suspend users.
  - FR-16: category CRUD and default tiers.
  - FR-17: analytics (active users, transaction volume, anomaly count, override rate).
  - FR-18: AI service health and switching adapters through config without downtime.
- **AI engine:**
  - FR-19: categorize an expense when no category is given.
  - FR-20: anomaly check on every expense (informational, never "fraud").
  - FR-21: monthly spend forecast.
  - FR-22: `HS = 100 × (0.35B + 0.25S + 0.20T + 0.20(1 − A))`.
  - FR-23: simulator.
  - FR-24: greedy rescue plan.
  - FR-25: assistant answers only through parameterized read-only SQL scoped to the user's user_id.

**Formulas (never change them):**
- B = clamp(1 − Σmax(0, spent − limit) / max(totalBudget, 1), 0, 1)
- S = clamp(((income − monthSpend)⁺ / income) / 0.20, 0, 1); income = 0 → S = 0
- T = clamp(1 − max(0, (predicted − lastMonth) / lastMonth), 0, 1); lastMonth = 0 → T = 1
- A = anomalous txns / txns this month; no txns → A = 0
- Store HS (2 dp) with B, S, T, A and an explanation.
- `SafeToSpend = Balance − EmergencyReserve − UnpaidBillsBeforeNextSalary − DailyEssential × max(1, DaysToSalary)`.
  - amount > SafeToSpend → RED, shortfall = amount − max(0, SafeToSpend).
  - Otherwise use the projected HS: ≥ 70 GREEN, 40–69 YELLOW, < 40 RED.
  - amount == SafeToSpend goes on to the HS check.
- Rescue: take FLEXIBLE budgets with available > 0, sorted by available descending; cut = min(available, remaining) until the shortfall is 0.
  - FLEXIBLE total < shortfall → "unrescuable".
  - NEVER touch PROTECTED budgets or the reserve.
  - Accept applies the cuts atomically; Decline changes nothing.
  - Verify against an exhaustive search on random cases.

**ML (each model is accepted only if it beats its baselines on the same frozen held-out test set):**

| Component | Model | Baselines | Evaluation |
|---|---|---|---|
| Categorization | DistilBERT fine-tuned (Colab) | majority class, keyword rules, TF-IDF + Logistic Regression | stratified 80/10/10 + 5-fold CV; accuracy, precision, recall, macro-F1, confusion matrix |
| Anomaly | Isolation Forest | Z-score, IQR | inject anomalies at 3–5× normal; precision, recall, F1, ROC-AUC |
| Forecast | LSTM (PyTorch; confirm with me first) | last month, moving average, Linear Regression | time-based split; MAE, RMSE, MAPE |

Dataset: Kaggle `ramyapintchy/personal-finance-data` (I download it into `ml/data/raw/`; it is synthetic, so profile its real columns first). Merchant text is augmented with team-verified real merchant names plus generated noise (typos, abbreviations).

**Non-functional requirements:**

| Operation | Limit |
|---|---|
| CRUD | ≤ 1.5 s |
| Categorize + anomaly | ≤ 500 ms |
| Simulate + rescue | ≤ 1 s |
| Forecast / assistant | ≤ 3 s |
| Load | 100 concurrent users |

Security: bcrypt; RBAC separating USER and ADMIN; strict user_id isolation; Pydantic validation on all input; HTTPS in production.

## 4. Decisions (already confirmed)
- **Categories:** Food, Transport, Shopping, Bills, Education are the ML classes. `Other` (is_ml_class=false) is used only as the low-confidence fallback (category_source=AI_FALLBACK, then ask the user to confirm) or when the user picks it.
- **Default tiers:** PROTECTED = Bills, Education. FLEXIBLE = Food, Transport, Shopping, Other.
- **Auth:** auth is built in FastAPI (bcrypt + JWT carrying user_id and role, 60-minute expiry). Logout = the client discards the token. Every request re-checks `is_active`, so a suspension takes effect immediately.
- **Passwords and email:** password is 8–72 **bytes** UTF-8 with ≥ 1 letter and ≥ 1 digit. Email is trimmed and lowercased; uniqueness is case-insensitive.
- **Expenses:** an expense larger than the balance is rejected; the balance can never be negative. The `client_ref` UUID is unique per user, and a duplicate gives 409.
- **Amounts:** > 0, at most 2 decimals (reject, never round), ≤ 10,000,000.00. Money is `Decimal`/NUMERIC(14,2), never float. Currency label: PKR.
- **Dates:** "today" uses Asia/Karachi. tx_date ≤ today. next_salary_date ≥ today (today allowed).
- **Database security:** RLS is enabled on every table with no policies (the backend owns the tables), so Supabase's auto REST API exposes nothing.
- **Errors:** body `{"error":{"code","message","fields"}}`. Status codes: 400 rule · 401 auth · 403 role · 404 not found or not yours · 409 duplicate · 422 validation.
- **Endpoints known from the SRDS:** `POST /auth/login`, `POST /transactions/expense`, `PATCH /transactions/{id}/category`.
- **Dev setup:** backend on the laptop (`uvicorn --host 0.0.0.0 --port 8000`); app on the Android emulator via `http://10.0.2.2:8000`. Cleartext HTTP is allowed in the **debug** manifest only.

## 5. Database schema (Alembic `0001_init`; UUID PKs via gen_random_uuid(); timestamptz; CHECK constraints for enums)
| Table | Columns |
|---|---|
| users | user_id, full_name, email (unique lower), password_hash, role (USER/ADMIN), is_active, created_at, updated_at |
| wallet_profiles | profile_id, user_id UNIQUE, current_balance ≥0, monthly_income ≥0, next_salary_date, emergency_reserve ≥0, updated_at |
| categories | category_id, name UNIQUE, default_tier, is_active, is_ml_class |
| transactions | transaction_id, user_id, tx_type (INCOME/EXPENSE), merchant (1–100), amount >0, category_id NULL, category_source (USER/AI/AI_FALLBACK), is_manual_override, ai_confidence, is_anomaly, anomaly_score, tx_date, client_ref; UNIQUE(user_id, client_ref); INDEX(user_id, tx_date DESC) |
| budgets | budget_id, user_id, category_id, month (1st of month), tier, limit_amount, spent_amount; UNIQUE(user_id, category_id, month) |
| bills | bill_id, user_id, title, amount, due_date, recurrence (NONE/MONTHLY), is_paid, paid_at |
| health_score_logs | hs_id, user_id, score_value, b_score, s_score, t_score, a_score, explanation JSONB, computed_at |
| rescue_plans | plan_id, user_id, purchase_merchant, proposed_amount, purchase_category_id, shortfall, status (PROPOSED/ACCEPTED/DECLINED), created_at, resolved_at |
| rescue_plan_items | item_id, plan_id (FK, cascade), category_id, cut_amount |
| category_overrides | override_id, transaction_id, user_id, old_category_id, new_category_id, model_name, ai_confidence, created_at |
| admin_audit_logs | audit_id, admin_id, action, target_user_id, details JSONB, created_at |
| ai_service_config | service_name PK, active_adapter, updated_by, updated_at |

Seed the 6 categories, plus 1 admin from `.env` (`scripts/seed_admin.py`).

## 6. Steps (Owner: K = Kafayat, AI/logic · H = Hamza, app/API/DB)
**Session 1, the 30% committee demo:**
- **0.1 (me):** install Git, Python 3.11, VS Code, Android Studio + an emulator, Flutter, and create the two Supabase projects. Help me verify with `flutter doctor -v`.
- **U.1 (H): UI screens with sample data** (Welcome, Dashboard, Transactions, Simulator + Rescue, 5-tab nav) in the §10 look. If `mobile/lib/screens/` already exists, keep it and build on it.
- **0.2 (H): connect the 3 layers.**
  - `backend/app/{config,db,main}.py`: `GET /health` runs `SELECT now()` and returns `{api, database, db_time}` (503 when the DB is down).
  - Flutter `mobile/` (project `smartspend_mobile`, org `com.smartspend`): a connection status banner in the existing shell (don't replace the UI screens).
  - Tests: backend stopped, wrong DB password, DATABASE_URL missing, localhost vs 10.0.2.2, airplane mode.
- **0.3 (H): schema + app shell.**
  - Backend layout: `app/{core,models,schemas,routers,services,ai}`. Alembic `0001_init` on dev and test, plus the seed.
  - Flutter: the §10 theme and a 5-tab bottom nav (Dashboard, Transactions, Simulator, Analytics, Assistant) with placeholders.
  - Tests: pytest /health on the test DB; migration up/down/up; RLS enabled on all tables; constraints reject bad rows; widget test of the shell.
- **1.1 (H): auth API.**
  - register (auto-creates wallet_profile) / login / me; `require_user` and `require_admin`; `GET /admin/users` (read-only).
  - Tests: duplicate email in another case; password 7 chars, 72 vs 73 bytes (Urdu characters), no digit; SQL-injection strings; 10 KB name; missing, extra and wrong-type fields; same generic 401 for a wrong password and an unknown email; expired, tampered, `alg=none` and wrong-secret tokens; USER → admin route = 403; a suspended user is blocked even with an already-issued token; no plaintext password in the DB.
- **1.2 (H): `GET/PUT /profile`.**
  - Tests: negative, zero, 3-decimal and huge values; past date, today, invalid dates; string numbers; nulls; isolation.
- **1.3 (H): auth UI.**
  - Login, Register, Profile (forced on first login), Logout; token in secure storage; session restore; 401 → back to login; ADMIN → admin users list.
  - Tests: widget, integration on the emulator, and a manual checklist.
- **2.1 (H): wallet API.**
  - Income, expense (manual category), `/wallet/summary`, `GET /transactions` (search, type, category, dates, pagination), `/categories`; `SELECT … FOR UPDATE`.
  - Tests: expense = balance (OK) and balance + 0.01 (rejected); zero balance; duplicate client_ref; 20 parallel expenses leave an exact balance; future date; Dec 31 → Jan 1; emoji, Urdu and `'; DROP TABLE` merchants stored verbatim; inactive category; cross-user access → 404.
- **2.2 (H): wallet UI.** Dashboard, Add Income/Expense, Transactions with filters, double-tap guard.
- **3.1 (K): dataset profile** (real stats → `docs/ml_reports/dataset_profile.md`), cleaning, category mapping, merchant augmentation, seed-42 stratified split; hash the frozen test set.
- **3.2 (K): baselines** (majority, keyword, TF-IDF word + char n-grams + LR), 5-fold CV, test metrics, confusion matrix; `ml/models/categorizer_tfidf_lr_v1.joblib` + metadata; confidence threshold chosen on the validation set.
- **3.3 (K + H): AI categorization live.**
  - `AIServiceAdapter` ABC, TfidfLr + Keyword fallback adapters, low confidence → Other + confirm; `PATCH /transactions/{id}/category` + override log; Flutter AI chip, confirm dialog, override sheet.
  - Tests: p95 < 500 ms on real test rows; junk, Roman-Urdu and unseen merchants; missing model file → keyword fallback.

**Later sessions:** 3.4 DistilBERT · B.1/B.2 budgets + bills · 4.1/4.2 anomaly · 5.1–5.3 forecast + Analytics screen · 6.1/6.2 Health Score + gauge · 7.1/7.2 simulator · 8.1/8.2 rescue plan · 9.1/9.2 assistant (intent parser + scoped SQL, no LLM) · 10.1–10.3 admin · 11.1 integration and performance tests · 11.2 HTTPS cloud deploy.

## 7. Testing rules
- No happy-path-only suites. Every endpoint needs normal, boundary, invalid-type, missing-field, auth (none / bad / wrong role), cross-user isolation and duplicate cases.
- Derive the cases from this spec; never invent expected behaviour.
- Integration tests use the real FastAPI app and the **Supabase test DB**. No DB mocks; truncate between tests.
- Use realistic data: Kaggle merchants, PKR-scale amounts, real calendar edges (Feb 29 2028).
- ML numbers come only from code run on the frozen test set. Never type a metric by hand; never tune on the test set; seed 42.
- Results must be deterministic (same output on a re-run).

## 8. Don'ts
- Don't change the formulas, weights or thresholds, or touch PROTECTED budgets or the reserve in a rescue.
- Don't use float for money, string-built SQL, or `SELECT *` in the API layer.
- Don't take user_id from the request body or path; it comes from the JWT only.
- Don't log passwords or tokens, or ever return password_hash.
- Don't commit `.env` or raw data.
- Don't use the word "fraud" in the UI; say "Unusual transaction".
- Don't do more than one step per turn.

## 9. Commands (PowerShell)
```
cd backend; .\.venv\Scripts\Activate.ps1; uvicorn app.main:app --reload --host 0.0.0.0 --port 8000   # Swagger /docs
alembic upgrade head ; $env:APP_ENV="test"; alembic upgrade head ; pytest -q
cd mobile; flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000 ; flutter test
```
Gotchas:
- Run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once.
- uvicorn `--reload` doesn't watch `.env`, so restart after editing it.
- Free Supabase projects pause after 7 idle days.
- Use only letters and digits in the DB password.

## 10. UI design (use this look in every Flutter screen)
- **Fonts:** Space Grotesk (headings, amounts) and Inter (body).
- **Colours:**

  | Use | Colour |
  |---|---|
  | Dark surface | #0B1F24 |
  | Dark card | #123A40 |
  | Light background | #F3F6F6 |
  | Cards | #FFFFFF |
  | Primary | #0F766E |
  | Accent on dark | #5EEAD4 |
  | Text | #0F1E21 |
  | Muted text | #5B6B6E |
  | Green | #16A34A |
  | Red | #DC2626 |
  | Warning | #B45309 |

- **Shapes and sizes:** radius 16–22; touch targets ≥ 44; pill buttons 48–56 high.
- **Welcome:** dark background; logo and name; headline "Check before you spend."; 3 feature cards (Health Score, Pre-Purchase Simulator, Bills & reserve protected); "Create account" pill (#5EEAD4) and "Log in" link.
- **Dashboard:** avatar initials + greeting + notifications button; dark balance card (wallet balance, Safe-to-Spend tile, next-salary tile); white Health Score card (semicircle gauge, Good/Caution/Critical chip, 1-line reason, "See what drives it"); 3 quick actions (Add income, Add expense, "Can I buy it?" in primary); Upcoming bills list.
- **Transactions:** title + add button; search field; filter chips (All, Income, Expense, Category, This month); grouped by day; each row has initial avatar, merchant, tags ("AI · Food 92%", "Unusual amount", "Other · Confirm category", "You set · Transport"), amount (green for income); tap a tag to override.
- **Simulator:** the planned item card; a result card (Green, Yellow or Red, a plain-language reason, Health now vs after); for Red, a Rescue Plan card listing the cuts per Flexible category ("of Rs X left"), a "Untouched: Bills, Education and your emergency reserve" note, and Decline / Accept buttons.
- **Bottom nav (white):** Dashboard, Transactions, Simulator, Analytics, Assistant; the active tab in primary.

**Start now with §0 (bootstrap), then stop and ask me.**
