# SESSION HANDOFF
Read this first, then CLAUDE.md. Rewrite this file at the end of every step (≤ 40 lines).

**Updated:** 2026-12-09 · **Phase:** Session 1 (30% demo) · **Progress:** laptop set up; backend running and tested; app not yet run on the phone

## State
- **DONE (last):** RUN_30_PERCENT §1, 2, 4, 5, 6 on the laptop. Python 3.11.9 venv; dev + test DB at Alembic 0001_init (12 tables, RLS, 6 categories); admin seeded on dev; uvicorn /health "connected"; `pytest -q` = 104 passed, 1 skipped (docs/test_logs/step_30pct_backend.md); Flutter project created, `flutter analyze` 0 errors, `flutter test` 38/38
- **NEXT (Step C, needs user's yes):** run the app on the user's REAL Android phone over USB (no emulator) → demo flow §7 → fill docs/test_logs/step_30pct_app.md
- **THEN:** §3 train categorizer (/health then shows tfidf_lr_v1; re-run the skipped latency test) → Step 3.1 Kaggle dataset profile
- **BLOCKED ON:** nothing. D15 (PyTorch) gets confirmed before Module 5.

## Step log (newest first)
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
- Phone over USB: 10.0.2.2 won't work. Use `adb reverse tcp:8000 tcp:8000` + API_BASE_URL=http://localhost:8000, or the laptop's Wi-Fi IP
- google_fonts pinned to 8.0.0: 9.x uses package:material_ui, so its TextTheme clashes with flutter/material (Flutter 3.50)
- Supabase is in Sydney: pytest takes ~15 min (~8.5 s/test). Session pooler URI + sslmode=require
- PowerShell activation: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once; `py` works after a VS Code restart
- Never print .env or URLs; tests DELETE all rows in the TEST project only (guarded)

## Resume prompt
"Read SESSION_HANDOFF.md and CLAUDE.md. Do the NEXT step only, then stop and ask me."
