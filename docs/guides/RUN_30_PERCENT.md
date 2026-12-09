# Run the 30% SmartSpend app (backend + database + AI + Flutter)

What runs after this guide:
- Register, log in and log out; profile setup; admin login with a user list (USER is blocked with 403)
- Add income and expenses; balance; search and filters; duplicate-tap protection
- AI category on expenses: auto category with %, "Other · Confirm" when unsure, tap-to-correct (logged)
- The Simulator tab is still a design demo (its real engine arrives in Module 7)

Before you start, you need ONBOARDING.md §1–§7 done: Python 3.11, Flutter, an emulator, both Supabase projects and the JWT secret.
Use 2 PowerShell windows: **T1 = backend** and **T2 = Flutter**.

---

## 1. Backend setup (T1, once)
```powershell
cd C:\dev\smartspend-ai\backend
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
copy .env.example .env
notepad .env        # fill DATABASE_URL, TEST_DATABASE_URL, JWT_SECRET, ADMIN_SEED_EMAIL, ADMIN_SEED_PASSWORD
```

## 2. Create the database tables (T1)
```powershell
alembic upgrade head                      # dev project
$env:APP_ENV="test"; alembic upgrade head # test project
Remove-Item Env:APP_ENV
python -m scripts.seed_admin              # creates the admin account from .env
```
Check: Supabase → Table Editor shows 12 tables, and `categories` has 6 rows (Food, Transport, Shopping, Bills, Education, Other).

## 3. Train the AI categorizer (T1, about 1–2 minutes)
```powershell
cd C:\dev\smartspend-ai
pip install -r ml\requirements.txt
python ml\src\train_categorizer.py
cd backend
```
This creates `ml\models\categorizer_tfidf_lr_v1.joblib` and `docs\ml_reports\categorization_baselines.md` (real metrics computed on your machine). If you skip this step, the backend still works with the keyword fallback.

## 4. Run the backend tests (T1). They use the TEST Supabase project only
```powershell
pytest -q
```
All tests must pass. Copy the summary line into `docs/test_logs/step_30pct_backend.md`. If any test fails, paste the output to Claude; **don't edit the test**.

## 5. Start the backend (T1, leave it running)
```powershell
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```
Open http://localhost:8000/health. It should show `"database":"connected"` and `"categorizer":"tfidf_lr_v1"`. Swagger: http://localhost:8000/docs

## 6. Flutter app (T2)
If you already did Step U.1, the `mobile` project exists. Otherwise create it:
```powershell
cd C:\dev\smartspend-ai
flutter create --org com.smartspend --project-name smartspend_mobile --platforms android,ios mobile
```
Then:
```powershell
cd C:\dev\smartspend-ai\mobile
flutter pub add http provider flutter_secure_storage google_fonts
```
1. Replace `mobile\lib\` and `mobile\test\` with the folders from the zip (delete the old `test\widget_test.dart`).
2. Open `mobile\android\app\build.gradle.kts` (or `build.gradle`). Set `minSdk = 26` (Groovy: `minSdkVersion 26`), replacing `flutter.minSdkVersion`.
3. Open `mobile\android\app\src\debug\AndroidManifest.xml` and add the line inside `<manifest>`:
   `<application android:usesCleartextTraffic="true"/>`
```powershell
flutter analyze        # no "error" lines allowed (blue "info" hints are OK)
flutter test           # validator/format tests must all pass
flutter run            # emulator running
```

## 7. Demo flow (this is also the manual test, so fill in `docs/test_logs/step_30pct_app.md`)
1. Welcome → **Create account** → Wallet setup (income, reserve, salary date) → Dashboard.
2. Dashboard → **Add income** "Monthly salary" Rs 85,000.
3. **Add expense** "KFC Gulberg", Rs 1,450, *Let AI decide* → snackbar "AI: Food (…%)".
4. Add expense "ZRK Traders 2291", Rs 2,300 → "Which category is this?" → choose Shopping.
5. Transactions → search "kfc"; filter Expense; tap a tag → change category.
6. Log out → log in as the admin → user list. (Postman/Swagger: a USER token on `/admin/users` gives 403.)
7. Show the Supabase tables and `docs/ml_reports/categorization_baselines.md` to the committee.

## Cloud backend (Render) — app works on any phone, any network
- **URL:** https://smartspend-jc57.onrender.com (Swagger: `/docs`, health: `/health`). This is the app's default server since v0.3.0.
- **Cold start:** the Render free tier sleeps after ~15 min idle. The first request wakes it, which can take about 60 s. The app calls `GET /health` (75 s timeout) at start and shows "Waking up the server…". If login/register times out, it says "The server is waking up, please try again in a few seconds". Before a demo, open `/health` in a browser a minute early.
- **Redeploy:** Render redeploys the backend automatically on every `git push` to `main`.
- **Local backend instead:** ⚙ Server address → enter the laptop IP (same Wi-Fi), or build with `--dart-define=API_BASE_URL=http://10.0.2.2:8000` (emulator). "Use default" in the dialog switches back to the cloud. Release builds only allow HTTPS servers; plain-HTTP laptop addresses need a debug build (`flutter run`).
- **Rebuild the release APK:**
```powershell
cd C:\dev\smartspend-ai\mobile
flutter analyze; flutter test
flutter build apk --release   # -> build\app\outputs\flutter-apk\app-release.apk
```
Install on a phone: copy the APK and open it (allow "Install unknown apps"), or `adb install -r build\app\outputs\flutter-apk\app-release.apk`.

## Troubleshooting
| Problem | Fix |
|---|---|
| `alembic` connection timeout | Use the Session pooler URI, not Direct; project paused → Restore |
| `ZoneInfoNotFoundError` | `pip install tzdata` (it's in requirements.txt) |
| pytest says "refusing to wipe the dev database" | TEST_DATABASE_URL must point to the separate test project |
| App: "Cannot reach the SmartSpend server" | Backend not running, or not started with `--host 0.0.0.0`; emulator uses 10.0.2.2 |
| App returns to login by itself | The token expired after 60 minutes. Log in again (expected) |
| `/health` shows `keyword_rules` | Model file missing or made with a different scikit-learn: re-run step 3 |
| Flutter `minSdkVersion` error from flutter_secure_storage | Step 6.2 |
