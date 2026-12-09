# Step 0.2: Connect the App, Backend and Database (beginner guide)

**Goal:** a screen in the SmartSpend app on the Android emulator shows
`Backend: connected · Database: connected · Database time: 2026-12-09T…`.
That one screen proves all three parts are wired together. Every later feature (login, wallet, AI) travels this same path.

```
 ┌────────────────────┐   HTTP  GET /health   ┌────────────────────────┐  SQL over TLS   ┌─────────────────────┐
 │ FRONTEND           │ ────────────────────▶ │ BACKEND                │ ──────────────▶ │ DATABASE            │
 │ Flutter app        │                       │ FastAPI (Python)       │                 │ Supabase PostgreSQL │
 │ (Android emulator) │ ◀──────────────────── │ runs on your laptop    │ ◀────────────── │ (in the cloud)      │
 └────────────────────┘   JSON {"database":   │ port 8000              │   SELECT now()  └─────────────────────┘
                               "connected"}   └────────────────────────┘
```

**Why the app never talks to the database directly:** the database password would then have to be inside the app, and anyone could extract it. The backend holds the password, checks who the user is, and only then reads or writes data. SRDS §2.1 requires exactly this design.

**Build order:** database → backend → frontend. Each part needs the one before it to exist.

You need **two PowerShell windows**: Terminal 1 runs the backend (keep it open), and Terminal 2 is for Flutter.
Before you start, finish ONBOARDING.md §1–§7 (tools installed, Supabase project created).

---

## Part A: Database (Supabase), about 5 minutes
1. In Supabase, open the `smartspend-dev` project and click **Connect** (top bar) → **Session pooler**.
2. Copy the URI and replace `[YOUR-PASSWORD]` with your database password:
   `postgresql://postgres.abcd1234:MyPass123@aws-0-ap-south-1.pooler.supabase.com:5432/postgres`
3. Change the start from `postgresql://` to `postgresql+psycopg://` (this tells Python which driver to use) and add `?sslmode=require` at the end (the connection must be encrypted):
   `postgresql+psycopg://postgres.abcd1234:MyPass123@aws-0-ap-south-1.pooler.supabase.com:5432/postgres?sslmode=require`

Keep this line; you'll paste it in Part B.

---

## Part B: Backend (FastAPI), about 15 minutes

### B1. Create the folders (Terminal 1)
```powershell
cd C:\dev\smartspend-ai
mkdir backend, backend\app
cd backend
```

### B2. Create a virtual environment
A virtual environment is a private box of Python libraries for this project only.
```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
```
Your prompt now starts with `(.venv)`. **Activate it every time you open a new terminal for the backend.**

### B3. Install the libraries
```powershell
python -m pip install --upgrade pip
pip install fastapi "uvicorn[standard]" sqlalchemy "psycopg[binary]" pydantic-settings
pip freeze | Out-File -Encoding utf8 requirements.txt
```
What each one does:

| Library | Role |
|---|---|
| fastapi | the web API framework |
| uvicorn | the server that runs it |
| sqlalchemy | talks to the database |
| psycopg | the PostgreSQL driver |
| pydantic-settings | reads `.env` |

### B4. Secrets file `.env` and `.gitignore`
In VS Code (**File → Open Folder → C:\dev\smartspend-ai**), create `backend\.env`:
```
DATABASE_URL=postgresql+psycopg://postgres.abcd1234:MyPass123@aws-0-ap-south-1.pooler.supabase.com:5432/postgres?sslmode=require
```
Create `backend\.gitignore`, so the password and the venv never go to GitHub:
```
.venv/
.env
__pycache__/
```

### B5. The code (4 files inside `backend\app\`)

**`app\__init__.py`**: leave it empty. It marks the folder as a Python package.

**`app\config.py`** reads settings from `.env`:
```python
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str  # required: the server refuses to start without it


settings = Settings()
```

**`app\db.py`** handles the database connection:
```python
from datetime import datetime

from sqlalchemy import create_engine, text

from app.config import settings

# pool_pre_ping: re-checks a pooled connection before using it (Supabase may close idle ones)
# connect_timeout: give up after 5 s instead of hanging when the DB is unreachable
engine = create_engine(
    settings.database_url,
    pool_pre_ping=True,
    connect_args={"connect_timeout": 5},
)


def get_db_time() -> datetime:
    """Run a real query on Supabase and return the database server's clock."""
    with engine.connect() as conn:
        return conn.execute(text("SELECT now()")).scalar_one()
```

**`app\main.py`** is the API itself:
```python
import logging

from fastapi import FastAPI
from fastapi.responses import JSONResponse

from app.db import get_db_time

logger = logging.getLogger("smartspend")

app = FastAPI(title="SmartSpend AI API", version="0.1.0")


@app.get("/health")
def health():
    """Called by the app to check that the backend AND the database are reachable."""
    try:
        db_time = get_db_time()
    except Exception as exc:  # wrong password, paused project, no internet ...
        # log only the error type: the full message could contain connection details
        logger.error("Database check failed: %s", type(exc).__name__)
        return JSONResponse(
            status_code=503,
            content={"api": "ok", "database": "error", "db_time": None},
        )
    return {"api": "ok", "database": "connected", "db_time": db_time.isoformat()}
```

### B6. Run the backend (Terminal 1, inside `backend`, venv active)
```powershell
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```
- `--reload` restarts the server whenever you save a **.py** file. It does **not** watch `.env`: after editing `.env`, stop the server (Ctrl+C) and start it again.
- `--host 0.0.0.0` lets the emulator (and your phone) reach it.
- Run this from the `backend` folder; otherwise `.env` isn't found.
- If Windows Firewall asks about Python, click **Allow** (private networks).

**Leave this terminal running.**

### B7. Check in a browser on the laptop
- http://localhost:8000/health shows `{"api":"ok","database":"connected","db_time":"2026-12-09T…"}` ✅
- http://localhost:8000/docs is Swagger, an automatic page where you can try every API endpoint. You'll use it a lot.

---

## Part C: Frontend (Flutter app), about 15 minutes

### C1. Create the Flutter project (Terminal 2)
```powershell
cd C:\dev\smartspend-ai
flutter create --org com.smartspend --project-name smartspend_mobile --platforms android,ios mobile
cd mobile
flutter pub add http
```
`http` is the package the app uses to call the backend. (The `ios` folder is only kept for SRDS iOS compatibility; you can't build iOS on Windows.)

### C2. Allow plain HTTP while developing
Android blocks `http://` by default; it only allows `https://`. The laptop backend has no HTTPS yet (that arrives with the cloud deployment in Phase 5), so allow HTTP in **debug builds only**.

Open `mobile\android\app\src\debug\AndroidManifest.xml` and add the `<application …/>` line so the file looks like this:
```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <application android:usesCleartextTraffic="true"/>
</manifest>
```
Keep any comment lines that were already there. Do **not** change the main manifest in `src\main\`.

### C3. Connection check screen
> **Already did Step U.1 (UI screens)?** Then skip Part C entirely (only run `flutter pub add http` inside `mobile`). Check the connection in the browser (B7) and run tests T0.2-02, 05, 06 and 10. Step 0.3 adds a live connection banner to your screens.

Otherwise, replace everything in `mobile\lib\main.dart`:
```dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Where the backend lives. 10.0.2.2 is how the Android EMULATOR reaches your laptop.
/// For a real phone, pass your laptop's IP:
/// flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8000',
);

void main() => runApp(const SmartSpendApp());

class SmartSpendApp extends StatelessWidget {
  const SmartSpendApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartSpend AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      home: const ConnectionCheckScreen(),
    );
  }
}

class ConnectionCheckScreen extends StatefulWidget {
  const ConnectionCheckScreen({super.key});

  @override
  State<ConnectionCheckScreen> createState() => _ConnectionCheckScreenState();
}

class _ConnectionCheckScreenState extends State<ConnectionCheckScreen> {
  bool _loading = true;
  String _backend = 'checking…';
  String _database = 'checking…';
  String _dbTime = '';

  @override
  void initState() {
    super.initState();
    _checkConnection();
  }

  Future<void> _checkConnection() async {
    setState(() {
      _loading = true;
      _backend = 'checking…';
      _database = 'checking…';
      _dbTime = '';
    });

    String backend;
    String database;
    String dbTime = '';
    try {
      final response = await http
          .get(Uri.parse('$apiBaseUrl/health'))
          .timeout(const Duration(seconds: 10));
      // The backend answers 200 (all good) or 503 (backend up, database down).
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      backend = body['api'] == 'ok' ? 'connected' : 'error';
      database = body['database'] == 'connected' ? 'connected' : 'error';
      dbTime = (body['db_time'] ?? '').toString();
    } catch (_) {
      // timeout, backend not running, wrong address, no internet, non-JSON reply
      backend = 'not reachable';
      database = 'unknown';
    }

    if (!mounted) return; // the screen was closed while we waited
    setState(() {
      _loading = false;
      _backend = backend;
      _database = database;
      _dbTime = dbTime;
    });
  }

  Widget _statusTile(String label, String value) {
    final ok = value == 'connected';
    return ListTile(
      leading: Icon(
        ok ? Icons.check_circle : Icons.error,
        color: ok ? Colors.green : Colors.red,
      ),
      title: Text(label),
      trailing: Text(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SmartSpend AI')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _statusTile('Backend', _backend),
            _statusTile('Database', _database),
            if (_dbTime.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Database time'),
                subtitle: Text(_dbTime),
              ),
            const SizedBox(height: 8),
            Text('API: $apiBaseUrl', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loading ? null : _checkConnection,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('Check again'),
            ),
          ],
        ),
      ),
    );
  }
}
```

### C4. Remove the template's counter test
`flutter create` made `mobile\test\widget_test.dart` for its demo counter app. That app no longer exists, so delete the file. Proper automated tests come in Step 0.3.

### C5. Run on the emulator
1. Start the emulator: Android Studio → Device Manager → ▶.
2. In Terminal 2 (inside `mobile`):
```powershell
flutter devices        # should list emulator-5554
flutter run
```
The first build takes 3–10 minutes; later builds are fast. While it runs, press `r` for hot reload and `q` to quit.

✅ **Success:** Backend shows a green "connected", Database shows a green "connected", and a database time appears.

---

## Part D: Real tests (do all of them, record the results)
Copy the results into `docs/test_logs/step_0.2.md` (the template is already there). Each test changes **one** thing, then puts it back.

| ID | What you do | Expected result |
|---|---|---|
| T0.2-01 | Everything running | App: Backend connected, Database connected, time shown |
| T0.2-02 | Open http://localhost:8000/health in the laptop browser | `"database":"connected"`, HTTP 200 |
| T0.2-03 | Stop the backend (Ctrl+C in Terminal 1), tap **Check again** | Backend: not reachable (within 10 s; the app doesn't freeze) |
| T0.2-04 | Start the backend again, tap **Check again** | Back to connected (recovery works) |
| T0.2-05 | In `.env`, change one letter of the password, save, **restart the backend**, then Check again | Backend connected, **Database error**; browser shows HTTP 503; Terminal 1 logs `Database check failed: OperationalError` and the password is **not** printed |
| T0.2-06 | Remove the `DATABASE_URL` line from `.env`, save, restart the backend | The server refuses to start: `database_url Field required` |
| T0.2-07 | Remove `?sslmode=require`, then restart | Note what happens (Supabase may still encrypt). Put it back; we always keep it |
| T0.2-08 | `flutter run --dart-define=API_BASE_URL=http://localhost:8000` | Backend: not reachable. Inside the emulator, "localhost" means the emulator itself, so 10.0.2.2 is correct |
| T0.2-09 | Turn on Airplane mode in the emulator, Check again | Backend: not reachable, no crash |
| T0.2-10 | Swagger http://localhost:8000/docs → GET /health → *Try it out* | Same JSON as T0.2-02 |
| T0.2-11 (optional) | Real phone on the same Wi-Fi: `flutter run --dart-define=API_BASE_URL=http://<laptop IPv4 from ipconfig>:8000` | Connected (if not, allow Python through Windows Firewall) |

Restore `.env` after T0.2-05 to T0.2-07 and confirm T0.2-01 passes again.

---

## Part E: If something fails
| Symptom | Cause → fix |
|---|---|
| `Activate.ps1 cannot be loaded` | Run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, then reopen the terminal |
| `ModuleNotFoundError: app` | You ran uvicorn outside the `backend` folder |
| `database_url Field required` but `.env` exists | You ran it from the wrong folder, or the file is named `.env.txt` (turn on "File name extensions" in Explorer) |
| Database error, and the log says `OperationalError` | Wrong password; the Direct URI instead of the Session pooler; project paused (Dashboard → Restore); or special characters in the password |
| `Cleartext HTTP traffic not permitted` | Step C2 is missing; do a full restart with `q` then `flutter run` (hot reload doesn't apply manifest changes) |
| App says not reachable but the browser works | The URL uses localhost (use 10.0.2.2), uvicorn is missing `--host 0.0.0.0`, or the firewall is blocking |
| `flutter devices` shows no emulator | Start it from Android Studio Device Manager first |

---

## What's next: Step 0.3 (done with Claude Code, after your approval)
- Create **all SmartSpend tables** in Supabase with Alembic migrations (users, wallet_profiles, categories, transactions, budgets, bills, …) and seed the 6 categories.
- Turn this screen into the real app shell: Material 3 bottom navigation with Dashboard, Transactions, Simulator, Analytics and Assistant tabs.
- Add automated tests (pytest + Flutter widget tests) on the test Supabase project.
