# Step 11.2 (partial) — Flutter app → Render cloud backend

Run: `cd mobile; flutter analyze; flutter test` (2026-12-09). `flutter analyze`: 0 errors, 0 warnings (17 info, all the existing `flutter/material` deprecation notice). `flutter test`: 65/65 passed.

New unit tests: `mobile/test/api_retry_test.dart` (fake HTTP client, no network).

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| CL-01 | `defaultApiBaseUrl` (no dart-define) | `https://smartspend-jc57.onrender.com` | same | Pass |
| CL-02 | GET /wallet/summary: network error, then 200 | 2 calls, body returned | 2 calls, body returned | Pass |
| CL-03 | GET /categories: hang past timeout, then 200 | 2 calls, body returned | same | Pass |
| CL-04 | GET /auth/me: fails every time | NETWORK error after exactly 2 calls | same | Pass |
| CL-05 | GET /transactions/1 → 404 | no retry (1 call) | 1 call | Pass |
| CL-06 | POST /transactions/expense: network error | 1 call, status-0 error | same | Pass |
| CL-07 | PUT /profile: network error | 1 call | 1 call | Pass |
| CL-08 | PATCH /transactions/1/category: network error | 1 call | 1 call | Pass |
| CL-09 | POST /transactions/income: timeout | 1 call, generic TIMEOUT text | same | Pass |
| CL-10 | POST /auth/login: timeout | 1 call, "The server is waking up, please try again in a few seconds." | same | Pass |
| CL-11 | POST /auth/register: timeout | same as CL-10 | same | Pass |
| CL-12 | `ApiClient().wakeTimeout` | 75 s | 75 s | Pass |
| CL-13 | wakeUp(), server 200 | GET `/health`, returns true | same | Pass |
| CL-14 | wakeUp(), network error | returns false, no throw | same | Pass |
| CL-15 | wakeUp(), hangs past wakeTimeout | returns false | same | Pass |
| CL-16 | `flutter build apk --release`, merged manifest | label "SmartSpend AI", versionName 0.3.0, versionCode 3, INTERNET, no usesCleartextTraffic | same | Pass |

Not yet tested on a real phone (waking screen, real cold start): that is Step C.
