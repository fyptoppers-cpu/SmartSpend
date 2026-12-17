# D25: Register name cannot contain digits

2026-12-17 · user request ("name of person can't be number"), outside the NEXT step. User chose "just block digits" (symbols still allowed) and to leave the Step 1.1 injection-text test unchanged.

- **Backend:** `backend/app/schemas.py::RegisterIn._name` rejects any Unicode `Nd` character → 422, field `full_name`, message "Full name cannot contain numbers".
- **App:** `mobile/lib/core/validators.dart::validateName` shows "Name cannot contain numbers" (same `\p{Nd}` rule).
- **Runs:** `backend/tests/test_auth.py` against the real app + Supabase TEST project: **46 passed** (twice). `mobile/test/validators_test.dart`: **51 passed** (twice).

## Backend (`test_auth.py`)
| ID | Input (full_name) | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| B1 | `12345` | 422, `full_name`, no row | 422, `full_name`, 0 rows | Pass |
| B2 | `Ali Raza 2` | 422, no row | 422, 0 rows | Pass |
| B3 | `4li Raza` | 422, no row | 422, 0 rows | Pass |
| B4 | `Ayesha 0 Khan` | 422, no row | 422, 0 rows | Pass |
| B5 | `علی رضا ۱۲` (Urdu digits) | 422, no row | 422, 0 rows | Pass |
| B6 | `علی ٣` (Arabic-Indic digit) | 422, no row | 422, 0 rows | Pass |
| B7 | `  99  ` | 422, no row | 422, 0 rows | Pass |
| B8 | `O'Brien-Khan` | 201, name kept | 201, name kept | Pass |
| B9 | `Muhammad A. Khan` | 201, name kept | 201, name kept | Pass |
| B10 | `Zainab (Zee)` | 201, name kept | 201, name kept | Pass |
| B11 | `Li` (2-char boundary) | 201, name kept | 201, name kept | Pass |
| B12 | `Robert'); DROP TABLE users;--` (existing test, unchanged) | 201, role USER, 1 row | 201, USER, 1 row | Pass |
| B13 | `عائشہ خان` (existing test, unchanged) | 201, name kept | 201, name kept | Pass |

## App (`validators_test.dart`, group "name")
| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| F1 | `Ayesha Khan` | null | null | Pass |
| F2 | `عائشہ خان` | null | null | Pass |
| F3 | `O'Brien-Khan` | null | null | Pass |
| F4 | `Muhammad A. Khan` | null | null | Pass |
| F5 | `Li` | null | null | Pass |
| F6 | `A` | error | error | Pass |
| F7 | `   ` | error | error | Pass |
| F8 | 101 × `A` | error | error | Pass |
| F9 | `12345` | "Name cannot contain numbers" | same | Pass |
| F10 | `Ali Raza 2` | error | error | Pass |
| F11 | `4li Raza` | error | error | Pass |
| F12 | `علی رضا ۱۲` | error | error | Pass |
| F13 | `علی ٣` | error | error | Pass |
