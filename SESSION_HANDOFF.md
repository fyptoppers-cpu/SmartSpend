# SESSION HANDOFF
Read this first, then CLAUDE.md. Rewrite this file at the end of every step (≤ 40 lines).

**Updated:** 2026-12-11 · **Phase:** Session 1 · **Progress:** 6.1, 6.2, 2.3, 6.3 on GitHub main; categorizer retrained on the laptop (branch step-3.2-laptop-retrain)

## State
- **Cloud backend:** https://smartspend-jc57.onrender.com (/health 200, DB connected). Render redeploys on every `git push` to main. Free tier sleeps → ~60 s cold start. Render still runs pre-6.1 code until main is pushed
- **DONE (last):** categorizer retrain on the laptop: metrics, test hash, report and predictions identical to the 12-09 run (twice); fixed a Windows console crash in ml/src/train_categorizer.py (UTF-8 stdout); categorizer tests 13/13 incl. latency (twice). Log: docs/test_logs/step_3.2_laptop_retrain.md
- **Before that:** 6.3 (D24 Health Score = income vs expenses) + 2.3 soft delete, pushed to GitHub main (29002fe)
- **NEXT (needs user's yes):** approve the retrain → merge + push; then Step 3.1 Kaggle dataset profile (user downloads ramyapintchy/personal-finance-data into ml/data/raw/). Team still has to verify ml/data/merchants/merchant_labels.csv
- **OPEN for Module 7:** the simulator's "projected HS ≥70/40" rule (PLAN §2) predates D24; confirm with the user before Step 7.x
- **ALSO PENDING:** Step C phone test results (docs/test_logs/step_30pct_app.md). Flutter web files committed (cf5179d); Edge dev run: `flutter run -d edge --dart-define=API_BASE_URL=http://localhost:8000` (D26 CORS, no browser flag)
- **THEN:** Step 3.1 profile notebook → D15 (PyTorch) confirmation before Module 5
- **Step 11.1 note:** Run RUN_LATENCY_TESTS=1 against Render for GET /health-score (and the categorizer latency test). Check that Render's region is close to Supabase's (Sydney); if not, that is the PR-01 fix, not query merging.
- **BLOCKED ON:** nothing. D15 (PyTorch) gets confirmed before Module 5.

## Step log (newest first)
- D26 (2026-12-17) | CORS for Flutter web dev (localhost/127.0.0.1 any port, no credentials, setting CORS_ORIGIN_REGEX) | backend/app/{main.py,core/config.py}, .env.example, tests/test_cors.py (20); log docs/test_logs/step_D26.md. Edge run no longer needs --disable-web-security
- D25 (2026-12-17, pushed 5f37450) | register name rejects digits in any script; symbols allowed | backend/app/schemas.py, tests/test_auth.py (+11); mobile/lib/core/validators.dart, test/validators_test.dart (+13); log docs/test_logs/step_D25.md
- 6.3 | D24 HS = income vs expenses + 70/30 bands, 50 backend + 24 widget tests | backend/app/{engines/health_score.py,services/health.py,schemas.py,models.py}, alembic 0003, tests/test_health_score_{engine,api}.py; mobile/lib/{core/models.dart,widgets/health_gauge.dart,screens/health_score_screen.dart,screens/dashboard_screen.dart}, test/health_score_ui_test.dart
- 2.3 | soft delete + app action + 25 tests | backend/alembic/versions/0002_tx_soft_delete.py, app/{models,schemas}.py, services/{wallet,health}.py, routers/wallet.py, tests/test_delete_transaction.py; mobile/lib/core/{api_client,models}.dart, screens/transactions_screen.dart, test/transaction_delete_test.dart; PLAN D23
- 6.2 | HS card + details screen + D21/D22 colours + 24 widget tests | mobile/lib/{core/models.dart,widgets/health_gauge.dart,screens/health_score_screen.dart,screens/dashboard_screen.dart}
- 6.1 | HS engine + D20 service + 2 endpoints + 53 tests | backend/app/{engines,services/health.py,routers/health.py}, PLAN D20

## Key facts for the next session
- API: /health, /auth/{register,login,me}, /profile, /categories, /wallet/summary, /transactions[/income|/expense|/{id} GET+DELETE|/{id}/category], /ai/categorize, /admin/{users,stats,ai/health}, **/health-score** (computes + logs), **/health-score/history?limit=** (newest first)
- HS (D24): response {score, band, month, month_income, month_expense, left, spent_pct, messages, computed_at}; band YELLOW is labelled "Amber" in the app
- Errors: {"error":{code,message,fields}}; money = decimal strings; client_ref UUID per form
- Categorizer: ml/src/train_categorizer.py → ml/models/categorizer_tfidf_lr_v1.joblib (trained, laptop-reproduced; /health shows tfidf_lr_v1). Run it with backend\.venv\Scripts\python.exe
- Flutter: provider Session (secure-storage token) → _Root picks Welcome / Profile setup / HomeShell / AdminUsers

## Gotchas
- Server address: saved under key `smartspend_server_url_v2` only when chosen in ⚙ dialog; pre-0.3.0 saved IPs are ignored in release, still used in debug. Release builds can't reach plain-HTTP laptops (no cleartext)
- Phone over USB: 10.0.2.2 won't work. Use `adb reverse tcp:8000 tcp:8000` + API_BASE_URL=http://localhost:8000, or the laptop's Wi-Fi IP
- Pure (no-DB) test modules override conftest's autouse `clean_db` with a no-op fixture; DB round trips dominate latency (~150 ms each to Sydney)
- google_fonts pinned to 8.0.0: 9.x uses package:material_ui, so its TextTheme clashes with flutter/material (Flutter 3.50)
- Supabase is in Sydney: pytest takes ~15 min (~8.5 s/test). Session pooler URI + sslmode=require
- PowerShell activation: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once; `py` works after a VS Code restart
- Never print .env or URLs; tests DELETE all rows in the TEST project only (guarded)

## Resume prompt
"Read SESSION_HANDOFF.md and CLAUDE.md. Do the NEXT step only, then stop and ask me."
