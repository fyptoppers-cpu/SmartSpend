# SESSION HANDOFF
Read this first, then CLAUDE.md. Rewrite this file at the end of every step (≤ 40 lines).

**Updated:** 2026-12-11 · **Phase:** Session 1 · **Progress:** 6.1 (backend) + 6.2 (Flutter) Health Score built on branches; neither pushed/merged

## State
- **Cloud backend:** https://smartspend-jc57.onrender.com (/health 200, DB connected). Render redeploys on every `git push` to main. Free tier sleeps → ~60 s cold start
- **DONE (last):** 6.2 on `step-6.2-health-ui` (branched from 6.1): dashboard Health Score card (gauge colour from server band), details screen (messages, 4 components with points, history, pull-to-refresh). flutter test 79/79 twice, analyze 0 errors. Manual rows M-01..06 in docs/test_logs/step_6.2.md still to fill
- **Before that:** 6.1 on `step-6.1-health-score`: engine + /health-score + /history; pytest 170 passed, 1 skipped (twice)
- **NEXT (needs user's yes):** user runs the manual checks for 6.2 and approves 6.1 + 6.2; then decide merge order (6.1 → main, then 6.2). Render serves main, so the APK shows "Couldn't load your Health Score" until 6.1 is merged and pushed
- **PLANNED (user, 2026-12-11):** Step 2.3 delete transaction (soft delete, balance restored, income delete refused if balance < 0) after 6.2 approval. D21 savings colour added in 6.2
- **ALSO PENDING:** Step C phone test results (APK on real phone → docs/test_logs/step_30pct_app.md); uncommitted `mobile/web/` (Edge dev run, user hasn't said whether to commit)
- **THEN:** §3 train categorizer (/health then shows tfidf_lr_v1; re-run the skipped latency test) → Step 3.1 Kaggle dataset profile
- **Step 11.1 note:** Run RUN_LATENCY_TESTS=1 against Render for GET /health-score (and the categorizer latency test). Check that Render's region is close to Supabase's (Sydney); if not, that is the PR-01 fix, not query merging.
- **BLOCKED ON:** nothing. D15 (PyTorch) gets confirmed before Module 5.

## Step log (newest first)
- 6.2 | HS card + details screen + 14 widget tests | mobile/lib/{core/models.dart,core/session.dart,widgets/health_gauge.dart,screens/health_score_screen.dart,screens/dashboard_screen.dart}, test/health_score_ui_test.dart
- 6.1 | HS engine + D20 service + 2 endpoints + 53 tests | backend/app/{engines,services/health.py,routers/health.py}, models (Budget, Bill, HealthScoreLog), schemas, PLAN D20
- 11.2-partial | Render default URL, wake-up, retry rules, release manifest, v0.3.0+3, APK | mobile/lib/core/*, screens/waking_screen.dart, test/api_retry_test.dart, RUN_30_PERCENT "Cloud backend"
- 30%-run | laptop setup, migrations, pytest 104/1 skip, no code fixes needed | docs/test_logs/step_30pct_backend.md, mobile/ (flutter create, pubspec, minSdk 26, debug cleartext)

## Key facts for the next session
- API: /health, /auth/{register,login,me}, /profile, /categories, /wallet/summary, /transactions[/income|/expense|/{id}|/{id}/category], /ai/categorize, /admin/{users,stats,ai/health}, **/health-score** (computes + logs), **/health-score/history?limit=** (newest first)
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
