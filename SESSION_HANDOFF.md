# SESSION HANDOFF
Read this first, then CLAUDE.md. Rewrite this file at the end of every step (≤ 40 lines).

**Updated:** 2026-12-09 · **Phase:** Session 1 (30% demo) · **Progress:** backend on Render; release APK v0.3.0 points to it

## State
- **Cloud backend:** https://smartspend-jc57.onrender.com (/health 200, DB connected). Render redeploys on every `git push` to main. Free tier sleeps → ~60 s cold start
- **DONE (last):** 11.2 partly: Flutter v0.3.0+3 defaults to the Render URL, wake-up screen (GET /health, 75 s), GET retried once / POST-PUT-PATCH never, release manifest HTTPS-only, label "SmartSpend AI". analyze 0 errors, `flutter test` 65/65, APK `mobile/build/app/outputs/flutter-apk/app-release.apk` (49.7 MB)
- **Before that:** RUN_30_PERCENT §1, 2, 4, 5, 6 on the laptop. Python 3.11.9 venv; dev + test DB at Alembic 0001_init (12 tables, RLS, 6 categories); admin seeded on dev; uvicorn /health "connected"; `pytest -q` = 104 passed, 1 skipped (docs/test_logs/step_30pct_backend.md); Flutter project created, `flutter analyze` 0 errors, `flutter test` 38/38
- **NEXT (Step C, needs user's yes):** install the release APK on the user's REAL Android phone (cloud backend, no USB/laptop needed) → demo flow §7 → fill docs/test_logs/step_30pct_app.md
- **THEN:** §3 train categorizer (/health then shows tfidf_lr_v1; re-run the skipped latency test) → Step 3.1 Kaggle dataset profile
- **BLOCKED ON:** nothing. D15 (PyTorch) gets confirmed before Module 5.

## Step log (newest first)
- 11.2-partial | Render default URL, wake-up, retry rules, release manifest, v0.3.0+3, APK | mobile/lib/core/*, screens/waking_screen.dart, test/api_retry_test.dart, RUN_30_PERCENT "Cloud backend"
- 30%-run | laptop setup, migrations, pytest 104/1 skip, no code fixes needed | docs/test_logs/step_30pct_backend.md, mobile/ (flutter create, pubspec, minSdk 26, debug cleartext)
- 30%-code | backend+tests, ML, Flutter API wiring | backend/**, ml/**, mobile/lib/**, docs/guides/RUN_30_PERCENT.md
- U.1-code | UI screens | mobile/lib/**
- 0.2-guide | connect guide | docs/guides/STEP_0.2_CONNECT.md
- P | plan + decisions D1, D3(+Other), D4 | CLAUDE.md, PLAN.md, ONBOARDING.md, TRACK.md

## Key facts for the next session
- API: /health, /auth/{register,login,me}, /profile, /categories, /wallet/summary, /transactions[/income|/expense|/{id}|/{id}/category], /ai/categorize, /admin/{users,stats,ai/health}
- Errors: {"error":{code,message,fields}}; money = decimal strings; client_ref UUID per form
- Categorizer: ml/src/train_categorizer.py → ml/models/categorizer_tfidf_lr_v1.joblib (not trained yet → keyword_rules fallback)
- Flutter: provider Session (secure-storage token) → _Root picks Welcome / Profile setup / HomeShell / AdminUsers

## Gotchas
- Server address: saved under key `smartspend_server_url_v2` only when chosen in ⚙ dialog; pre-0.3.0 saved IPs are ignored in release, still used in debug. Release builds can't reach plain-HTTP laptops (no cleartext)
- Phone over USB: 10.0.2.2 won't work. Use `adb reverse tcp:8000 tcp:8000` + API_BASE_URL=http://localhost:8000, or the laptop's Wi-Fi IP
- google_fonts pinned to 8.0.0: 9.x uses package:material_ui, so its TextTheme clashes with flutter/material (Flutter 3.50)
- Supabase is in Sydney: pytest takes ~15 min (~8.5 s/test). Session pooler URI + sslmode=require
- PowerShell activation: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once; `py` works after a VS Code restart
- Never print .env or URLs; tests DELETE all rows in the TEST project only (guarded)

## Resume prompt
"Read SESSION_HANDOFF.md and CLAUDE.md. Do the NEXT step only, then stop and ask me."
