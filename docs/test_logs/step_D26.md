# D26: CORS for the Flutter web dev run

2026-12-17 · user request. Edge dev run (`http://localhost:54970`) was blocked: "No 'Access-Control-Allow-Origin' header".

- **Backend:** `app/main.py` adds `CORSMiddleware` when `settings.cors_origin_regex` is non-empty; `app/core/config.py` default allows `http://localhost` / `http://127.0.0.1` on any port. No credentials. `.env.example` documents `CORS_ORIGIN_REGEX`.
- **Runs:** `backend/tests/test_cors.py` (real app, no DB writes): **20 passed** (twice). Together with `test_auth.py` against the Supabase TEST project: **66 passed**.

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| C1 | Preflight POST /auth/register from `http://localhost:54970` | 200, ACAO = origin, Authorization + Content-Type allowed, no credentials header | same | Pass |
| C2 | Preflight from `http://127.0.0.1:8080` | 200, ACAO = origin | same | Pass |
| C3 | Preflight from `http://localhost` (no port) | 200, ACAO = origin | same | Pass |
| C4–C8 | Preflight with method GET / POST / PUT / PATCH / DELETE | 200, method listed | same | Pass |
| C9 | Preflight from `https://evil.example.com` | 400, no ACAO | same | Pass |
| C10 | `http://localhost.evil.com` | 400, no ACAO | same | Pass |
| C11 | `http://evil.com/http://localhost` | 400, no ACAO | same | Pass |
| C12 | `https://localhost:54970` | 400, no ACAO | same | Pass |
| C13 | `http://192.168.1.10:54970` | 400, no ACAO | same | Pass |
| C14 | `http://localhost:abc` | 400, no ACAO | same | Pass |
| C15 | `null` | 400, no ACAO | same | Pass |
| C16 | Preflight asking for header `x-evil` | 400 | 400 | Pass |
| C17 | POST /auth/register name `Ali 2` from localhost | 422 with ACAO, `full_name` in fields | same | Pass |
| C18 | GET /auth/me no token from localhost | 401 with ACAO | same | Pass |
| C19 | GET /health from `http://127.0.0.1:61000` | 200 with ACAO | same | Pass |
| C20 | GET /auth/me from `https://evil.example.com` | 401, no ACAO | same | Pass |
| C21 | GET /auth/me with no Origin (Android app) | 401, no ACAO | same | Pass |
