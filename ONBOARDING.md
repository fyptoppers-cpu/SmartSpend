# ONBOARDING — Fresh Windows laptop → ready to build SmartSpend AI

Follow these steps in order. Tick each verification before moving on. All commands run in **PowerShell** unless stated otherwise.
This is **Step 0.1** in TRACK.md.

## Hardware check
- Windows 10/11, 64-bit.
- RAM: 8 GB minimum (Flutter minimum); 16 GB recommended for running the Android emulator alongside VS Code.
- Disk: about 40 GB free (Android Studio + SDK + emulator image about 15–20 GB, Flutter about 3 GB, Python ML libraries about 3 GB, plus margin).
- Enable virtualization (VT-x/AMD-V) in BIOS so the emulator is fast. Check with Task Manager → Performance → CPU → "Virtualization: Enabled".

---

## 1. Git for Windows
Download from https://git-scm.com/downloads/win and keep the defaults.
Verify: `git --version`
Claude Code also uses Git Bash as its shell tool.

## 2. Python 3.11 (SRDS requires 3.10+; 3.11 works with torch, transformers and scikit-learn)
1. Get the Windows 64-bit installer for 3.11.x from https://www.python.org/downloads/windows/.
2. On the first screen, tick **"Add python.exe to PATH"**, then click Install Now.
3. Verify: `py -3.11 --version`
4. Allow venv activation scripts (one time): `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`

## 3. Editors (named in proposal §7)
- **VS Code** from https://code.visualstudio.com. Install these extensions: *Python*, *Jupyter*, *Flutter* (this also installs *Dart*).
- **PyCharm** (optional) — the free/community edition is enough.

## 4. Android Studio (proposal §7; Flutter needs the full Android Studio)
1. Install from https://developer.android.com/studio and run the setup wizard with the **Standard** install.
2. Open **More Actions → SDK Manager → SDK Tools** and tick:
   - Android SDK Command-line Tools (latest)
   - Android SDK Build-Tools
   - Android SDK Platform-Tools
   - Android Emulator

   Click Apply.
3. Open **More Actions → Virtual Device Manager → Create device**: Pixel (any) with a recent stable system image (API 34 or 35, x86_64). The app's minSdk is 26 (Android 8.0), so any image ≥ 26 works.
4. Start the emulator once to confirm it boots.

## 5. Flutter SDK
**Option A (Flutter's recommended route):**
1. In VS Code press `Ctrl+Shift+P` → **Flutter: New Project**.
2. When asked, choose **Download SDK** and pick `C:\dev` (a path with **no spaces**; not Program Files).
3. Accept **Add SDK to PATH**.

**Option B (manual):** download the stable zip from https://docs.flutter.dev/install/manual, extract it to `C:\dev\flutter`, and add `C:\dev\flutter\bin` to the user PATH.

Then open a **new** PowerShell:
```powershell
flutter --version
flutter doctor --android-licenses   # answer y to all
flutter doctor -v
```
✅ Done when "Flutter" and "Android toolchain" are green. A warning for *Visual Studio – develop Windows apps* can be **ignored** (we only target Android). The same goes for *Chrome* (web is not targeted).

## 6. Claude Code (CLI)
Claude Code needs a paid Claude plan (Pro, Max, Team, Enterprise) or a Console account. The free plan does not include it.
```powershell
irm https://claude.ai/install.ps1 | iex
# open a NEW terminal
claude --version
claude doctor
```
The first `claude` run opens the browser to log in. This is a login, not an API key.

---

## 7. Accounts and keys (step by step)

### Summary: what needs a key or secret?
| Item | Needed? | When | Cost | Where it goes |
|---|---|---|---|---|
| Supabase **dev** DB connection string | **YES** | Step 0.2 | Free | `backend/.env` → `DATABASE_URL` |
| Supabase **test** DB connection string | **YES** | Step 0.2 | Free | `backend/.env` → `TEST_DATABASE_URL` |
| JWT secret | **YES** (you generate it) | Step 0.2 | Free | `backend/.env` → `JWT_SECRET` |
| Admin seed email/password | **YES** (you choose) | Step 1.1 | — | `backend/.env` |
| Claude login | YES (for Claude Code) | now | paid plan | browser login |
| Kaggle account | YES (dataset download) | Step 3.1 | Free | no key needed for manual download |
| Google account (Colab GPU) | later | Step 3.4 / 5.2 | Free | browser login |
| Hugging Face token | **NO** (public DistilBERT downloads without one) | — | — | — |
| Supabase anon / service_role keys | **NO** (Flutter never talks to Supabase; the backend uses the DB string) | — | — | — |
| OpenAI / Anthropic / Gemini API key | **NO** (the spec uses no LLM; the assistant is rule-based plus SQL) | — | — | — |

### 7.1 Supabase (two projects; the free plan allows 2 active projects)
1. Sign up at https://supabase.com, then click **New project**.
2. Name: `smartspend-dev`. Region: the closest available (e.g., *South Asia (Mumbai)*).
3. **Database password:** use a long **letters+digits only** password (no `@ : / ? # %`; those break the URL). Save it in a password manager.
4. If the creation form offers to turn **off** the *Data API*, turn it off. We don't use it, and our migrations also enable RLS so nothing is exposed.
5. Once created, click **Connect** (top bar) → **Session pooler** and copy the URI. It looks like:
   `postgresql://postgres.<PROJECT-REF>:[YOUR-PASSWORD]@aws-<n>-<region>.pooler.supabase.com:5432/postgres`
   Use the *Session pooler*, not *Direct connection*: the direct connection is IPv6-only on the free plan, and most Pakistani ISPs are IPv4.
6. Repeat steps 1–5 for a second project named `smartspend-test`.
7. ⚠️ Free projects **pause after 7 days with no activity**. Open both dashboards the day before the committee demo and restore them if they're paused.

### 7.2 JWT secret (generate locally; never share it)
```powershell
py -3.11 -c "import secrets; print(secrets.token_hex(32))"
```

### 7.3 `backend/.env` (created in Step 0.2 from `.env.example`; fill in your values)
```
APP_ENV=dev
DATABASE_URL=postgresql+psycopg://postgres.<DEV-REF>:<PWD>@aws-<n>-<region>.pooler.supabase.com:5432/postgres?sslmode=require
TEST_DATABASE_URL=postgresql+psycopg://postgres.<TEST-REF>:<PWD>@aws-<n>-<region>.pooler.supabase.com:5432/postgres?sslmode=require
JWT_SECRET=<64 hex chars from 7.2>
JWT_EXPIRE_MINUTES=60
APP_TIMEZONE=Asia/Karachi
MAX_TXN_AMOUNT=10000000.00
CATEGORIZER_ADAPTER=tfidf_lr
ADMIN_SEED_EMAIL=<admin email>
ADMIN_SEED_PASSWORD=<strong password>
```
Note: the copied URI starts with `postgresql://`. Change it to `postgresql+psycopg://` (the SQLAlchemy driver prefix).

### 7.4 Kaggle dataset (Step 3.1)
1. Create an account at https://www.kaggle.com.
2. Open https://www.kaggle.com/datasets/ramyapintchy/personal-finance-data and click **Download**.
3. Unzip the file into `smartspend-ai\ml\data\raw\`.

No API key is needed. (The optional Kaggle CLI token `kaggle.json` is not required.)

---

## 8. Create the project folder and start Claude Code
```powershell
mkdir C:\dev\smartspend-ai; cd C:\dev\smartspend-ai
git init
# copy CLAUDE.md, PLAN.md, TRACK.md, SESSION_HANDOFF.md, ONBOARDING.md here
mkdir docs\source   # copy SRDS PDF + revised proposal DOCX here
claude
```
First prompt to paste into Claude Code:
> Read SESSION_HANDOFF.md and CLAUDE.md. Do the NEXT step only, following the step workflow, then stop and ask me.

## 9. Libraries installed later (by Claude Code inside the steps — you don't install them now)
| Where | Packages | Step |
|---|---|---|
| backend venv | fastapi, uvicorn[standard], pydantic, pydantic-settings, sqlalchemy, psycopg[binary], alembic, bcrypt, pyjwt, email-validator, pytest, httpx | 0.2 / 1.1 |
| ml venv | pandas, numpy, scikit-learn, joblib, matplotlib, jupyter | 3.1 |
| ml (Colab) | torch, transformers | 3.4, 5.2 |
| Flutter | http, provider, flutter_secure_storage, intl (+ fl_chart later) | 0.2 / 1.3 |

Versions get pinned into `requirements.txt` / `pubspec.lock` the first time they're installed.

## 10. Final verification (Step 0.1 is done when all of these pass)
```powershell
git --version
py -3.11 --version
flutter doctor -v        # Flutter + Android toolchain green
adb devices              # shows emulator-5554 while the emulator runs
claude --version
```
Also confirm: both Supabase projects show **Active**; both Session-pooler URIs and the DB password are saved; the JWT secret is generated.

## 11. Troubleshooting
| Symptom | Fix |
|---|---|
| `Activate.ps1 cannot be loaded` | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| App can't reach the backend on the emulator | Use `http://10.0.2.2:8000`, not localhost; run uvicorn with `--host 0.0.0.0` |
| App can't reach the backend on a real phone | Same Wi-Fi; use the laptop's IPv4 from `ipconfig`; allow Python through Windows Firewall |
| `Cleartext HTTP traffic not permitted` | Only the debug manifest allows HTTP (set in Step 0.2) |
| DB connection timeout | You're using the Direct (IPv6) string; switch to the Session pooler |
| `password authentication failed` | Special characters in the password; reset it in Supabase → Database settings |
| Supabase project "Paused" | Dashboard → Restore project |
| `flutter` not recognized | Open a new terminal; check that `C:\dev\flutter\bin` is on PATH |
