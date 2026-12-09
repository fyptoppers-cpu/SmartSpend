# Test log: Step 0.2 (connect App ↔ Backend ↔ Database)
Tester: ______ · Date: ______ · Device: emulator API __ / phone ______

| ID | Input / action | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| T0.2-01 | All three running, app opened | Backend connected, Database connected, DB time shown | | |
| T0.2-02 | Browser GET localhost:8000/health | 200, `"database":"connected"` | | |
| T0.2-03 | Backend stopped, Check again | "not reachable" within 10 s, no freeze | | |
| T0.2-04 | Backend restarted, Check again | connected again | | |
| T0.2-05 | Wrong DB password in .env | Backend connected, Database error, HTTP 503, password not in log | | |
| T0.2-06 | DATABASE_URL removed | server refuses to start: `database_url Field required` | | |
| T0.2-07 | `?sslmode=require` removed | observe and note; restore it | | |
| T0.2-08 | API_BASE_URL=localhost on emulator | Backend not reachable | | |
| T0.2-09 | Emulator airplane mode | Backend not reachable, no crash | | |
| T0.2-10 | Swagger GET /health | same as T0.2-02 | | |
| T0.2-11 | Real phone via laptop IPv4 (optional) | connected | | |

Re-run T0.2-01 after restoring `.env`: ______
