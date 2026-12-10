# SESSION HANDOFF
Read this first, then CLAUDE.md. Rewrite this file at the end of every step (≤ 40 lines).

**Updated:** 2026-12-11 · **Phase:** Session 1 · **Progress:** 6.1 + 6.2 approved and merged into local main (NOT pushed); 2.3 built on its branch

## State
- **Cloud backend:** https://smartspend-jc57.onrender.com (/health 200, DB connected). Render redeploys on every `git push` to main. Free tier sleeps → ~60 s cold start. Render still runs pre-6.1 code until main is pushed
- **DONE (last):** 2.3 on `step-2.3-delete-transaction`: migration 0002 (`transactions.deleted_at`, applied to dev + test DBs), `DELETE /transactions/{id}` (soft delete, D23), every read filters deleted rows (list, by id, override, summary, Health Score), bin icon + confirm dialog in the Transactions list. Bonus fix: summary month totals now "0.00", not "0". Tests: backend DT01..16, Flutter TD-01..09 (98/98 twice)
- **NEXT (needs user's yes):** user confirms D23 details + runs manual M-01..04 (docs/test_logs/step_2.3.md) and 6.2's M-01..06; approve 2.3 → merge into main; ask before `git push` (push redeploys Render and needs `alembic upgrade head` on the prod DB, i.e. the dev Supabase project)
- **ALSO PENDING:** Step C phone test results (docs/test_logs/step_30pct_app.md); uncommitted `mobile/web/`, `mobile/.metadata`, `mobile/analysis_options.yaml` (Edge dev run, user hasn't said whether to commit)
- **THEN:** §3 train categorizer (/health then shows tfidf_lr_v1; re-run the skipped latency test) → Step 3.1 Kaggle dataset profile
- **Step 11.1 note:** Run RUN_LATENCY_TESTS=1 against Render for GET /health-score (and the categorizer latency test). Check that Render's region is close to Supabase's (Sydney); if not, that is the PR-01 fix, not query merging.
- **BLOCKED ON:** nothing. D15 (PyTorch) gets confirmed before Module 5.

## Step log (newest first)
- 2.3 | soft delete + app action + 25 tests | backend/alembic/versions/0002_tx_soft_delete.py, app/{models,schemas}.py, services/{wallet,health}.py, routers/wallet.py, tests/test_delete_transaction.py; mobile/lib/core/{api_client,models}.dart, screens/transactions_screen.dart, test/transaction_delete_test.dart; PLAN D23
- 6.2 | HS card + details screen + D21/D22 colours + 24 widget tests | mobile/lib/{core/models.dart,widgets/health_gauge.dart,screens/health_score_screen.dart,screens/dashboard_screen.dart}
- 6.1 | HS engine + D20 service + 2 endpoints + 53 tests | backend/app/{engines,services/health.py,routers/health.py}, PLAN D20

## Key facts for the next session
- API: /health, /auth/{register,login,me}, /profile, /categories, /wallet/summary, /transactions[/income|/expense|/{id} GET+DELETE|/{id}/category], /ai/categorize, /admin/{users,stats,ai/health}, **/health-score** (computes + logs), **/health-score/history?limit=** (newest first)
- HS: response {score, band, b, s, t, a, explanation{components, messages≤4, weakest, month, predictor}, computed_at}; predictor = `predict_month_spend()` (3-month mean) until Step 5.3
- Errors: {"error":{code,message,fields}}; money = decimal strings; client_ref UUID per form
- Categorizer: ml/src/train_categorizer.py → ml/models/categorizer_tfidf_lr_v1.joblib (not trained yet → keyword_rules fallback)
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
