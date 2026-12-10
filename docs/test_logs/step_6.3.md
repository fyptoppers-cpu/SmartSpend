# Step 6.3: Health Score = this month's income vs expenses (D24)

Branch `step-6.3-hs-income-ratio` (from main after 2.3) · 2026-12-11.

**User decision (2026-12-11):**
- Replace the SRDS four-part formula with `score = (income − expenses) / income × 100`.
- Use this month's recorded totals.
- Bands: green ≥ 70, amber 30 to < 70, red < 30.
- Show "Spent N% of income (Rs X of Rs Y)".

**Migration:** `0003_hs_income_ratio` (old component columns nullable), applied to the dev and test DBs.

**Requirement changed, so tests were replaced:** the Step 6.1/6.2 tests checked the removed formula and the D21/D22 colours. They were replaced, not edited to pass:
- `test_health_score_engine.py`
- `test_health_score_api.py`
- `health_score_ui_test.dart`

In Step 2.3, DT13 compared the old `b/s/t/a` keys; it now compares the D24 keys and keeps the same scenario.

**Results:**
- Backend:
  - engine: **34 passed**;
  - API with DT13: **25 passed, 1 skipped** (HA16 latency, gated as before).
- Flutter:
  - whole suite run twice: **97 passed**, **97 passed**;
  - `flutter analyze`: 0 errors, 0 warnings (20 info, the existing `flutter/material.dart` deprecation notice).

## Engine (pure, no DB)

| ID | Input (income, expenses) | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| HI01 | 100,000.00, 81,000.00 (user's example) | 19.00 RED; left 19,000.00; spent 81.00; message "PKR 19,000.00 (19%) … left" + "spending at most PKR 30,000.00 of PKR 100,000.00" | same | Pass |
| HI02 | 85,000.00, 12,750.00 | 85.00 GREEN, spent 15.00, one message only | same | Pass |
| HI03 | 100,000.00 vs 0 / 30,000 / 30,010 / 50,000 / 70,000 / 70,010 / 100,000 | 100.00 G / 70.00 G / 69.99 amber / 50.00 amber / 30.00 amber / 29.99 R / 0.00 R | same | Pass |
| HI04 | `band_for` 100, 70.00, 69.99, 30.00, 29.99, 0 | G, G, amber, amber, R, R | same | Pass |
| HI05 | 50,000.00, 50,000.00 | 0.00 RED, left 0.00, spent 100.00, "spent all of this month's income" | same | Pass |
| HI06 | 50,000.00, 60,000.00 | 0.00 RED (clamped), left −10,000.00, spent 120.00, "PKR 10,000.00 more than your income" | same | Pass |
| HI07 | 0, 0 | 0.00 RED, spent_pct null, "No income recorded this month yet…" | same | Pass |
| HI08 | 0, 1,450.00 | 0.00, spent_pct null, left −1,450.00, 2nd message "You have spent PKR 1,450.00 this month." | same | Pass |
| HI09 | 3/1 · 200.00/0.01 · 8/1 | 66.67 · 100.00 with spent 0.01 (ROUND_HALF_UP of 99.995 / 0.005) · 87.50 | same | Pass |
| HI10 | 0.01/0 · 0.01/0.01 · 999,999,999,999.99/1 · …/999,999,999,998.99 | 100.00 · 0.00 · 100.00 (left exact) · 0.00 | same | Pass |
| HI11 | income 60,000, expenses 0 → 70,000 in steps of 2,500 | score never rises as spending rises | same | Pass |
| HI12 | 6 inputs incl. "1E+2" | score, income, expenses, left, spent_pct always exactly 2 dp | same | Pass |
| HI13 | 6 inputs | formula "income_ratio_v1"; no message says "fraud" | same | Pass |
| HI14 | 123,456.78, 98,765.43 × 50 runs | one identical result: 20.00 RED with the same 2 messages | same | Pass |
| HI15 | 1,000 calls | < 5 ms per call | same | Pass |
| HI16 | float, int, bool, str, −0.01, −1, NaN, Infinity | TypeError ×4, ValueError ×4 | same | Pass |

## API (real app + Supabase TEST project, clock pinned)

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| HA01 | Feb income 300,000 + expense 90,000 (ignored); Mar income 100,000; expenses 45,000 + 24,000 + 12,000 | exact keys; 19.00 RED, month 2027-03-01, income 100000.00, expense 81000.00, left 19000.00, spent 81.00, 2 messages; 1 log row with score 19.00, b/s/t/a NULL, formula "income_ratio_v1" | same | Pass |
| HA02 | Profile monthly income 500,000, no income transactions | 0.00, month_income 0.00, spent_pct null (Profile figure not used, option a) | same | Pass |
| HA03 | brand-new user | "0.00" RED, all money "0.00", spent_pct null | same | Pass |
| HA04 | income 100,000; expense 30,000 / 30,010 / 70,000 / 70,010 | 70.00 G / 69.99 amber / 30.00 amber / 29.99 R; history shows the same band | same | Pass |
| HA05 | Dec 31 2027: income 60,000 + expense 6,000; then clock → Jan 1 2028 | 90.00; then 0.00, month 2028-01-01 | same | Pass |
| HA06 | Feb 29 2028: income Feb 1, expense 20,000 on Feb 29 | 75.00 GREEN, spent 25.00 | same | Pass |
| HA07 | Mar income 50,000, Mar expense 60,000 (paid from Feb balance) | 0.00 RED, left −10000.00, spent 120.00 | same | Pass |
| HA08 | income 100,000, expense 81,000 → delete the expense | 19.00 → 100.00 | same | Pass |
| HA09 | no token / bad token / ADMIN, both endpoints | 401 UNAUTHORIZED / 401 INVALID_TOKEN / 403 FORBIDDEN | same | Pass |
| HA10 | suspended user | 403 ACCOUNT_SUSPENDED, no log row | same | Pass |
| HA11 | A: income 90,000, expense 45,000; B: income 40,000 | A 50.00 twice; B 100.00 with expense 0.00; histories 2 vs 1, disjoint | same | Pass |
| HA12 | 3 computations | history newest first, keys {hs_id, score, band, computed_at}; limit 2 = first two | same | Pass |
| HA13 | limit 0 / 101 / abc / −1 / 1.5 | 422 VALIDATION_ERROR on "limit" | same | Pass |
| HA14 | limit 1 and 100 | accepted | same | Pass |
| HA15 | an old four-part log row (35.00, b/s/t/a set) + a new one | both listed; old one banded "YELLOW" by the D24 thresholds | same | Pass |
| HA16 | latency p95 | skipped locally (RUN_LATENCY_TESTS, Step 11.1) | skipped | — |
| DT13 (2.3) | A's deleted transactions vs B who never had them | identical score, band, income, expense, left, spent_pct, messages | same | Pass |

## Flutter (fake server)

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| UI-01 | `HealthScore.fromJson` (HA01 shape) | strings kept: 19.00, RED, 2026-12-01, 100000.00, 81000.00, 19000.00, 81.00 | same | Pass |
| UI-02 | spent_pct null | hasIncome false | same | Pass |
| UI-03 | history item | id, score, band kept | same | Pass |
| UI-04 | `formatPct` 81.00, 12.50, 0.01, 100.00, 120.00, 0.00, 7.05 | 81%, 12.5%, 0.01%, 100%, 120%, 0%, 7.05% | same | Pass |
| UI-05 | `healthSpentLine` normal / overspent / no income | "Spent 81% of income (Rs 81,000.00 of Rs 100,000.00)" / "Spent 120% …" / "No income recorded this month · Rs 1,450.00 spent" | same | Pass |
| UI-06 | `healthChangeText` | (−12.50), (+12.50), (no change), (−0.01), (+0.01) | same | Pass |
| UI-07 | gauge 100.00/70.00 GREEN, 69.99/30.00 YELLOW, 29.99/0.00 RED | green, green, amber "Amber", amber, red, red; one semantics label each | same | Pass |
| UI-08 | gauge 75.00 with band RED | red (server band wins) | same | Pass |
| UI-09 | details, HA01 data + 2 history items | chip "Red", red arc; Income/Expenses/Left rows; spent line + bar 0.81 in red; both messages; formula note; no "Score breakdown"; history newest first; only the history GET | first run: the test put `closeTo` inside a Dart record (matchers aren't applied there), so it failed with the right value 0.81 → split into two expects; then Pass | Pass |
| UI-10 | details, 85.00 GREEN, empty history | green arc + bar, tick icon, "No scores yet." | same | Pass |
| UI-11 | details, overspent | Left "−Rs 10,000.00" in red, bar full | same | Pass |
| UI-12 | details, no income | no bar; "No income recorded this month · Rs 0.00 spent" | same | Pass |
| UI-13 | history → HTTP 500 | error + Retry, score still shown, 1 call | same | Pass |
| UI-14 | pull to refresh → 50.00 YELLOW | 1 GET /health-score, "Amber", amber arc, "Spent 50% …" | same | Pass |
| UI-15 | dashboard, 19.00 RED | red arc, status "Red" in red, spent line in red, hint line; tap opens details without recomputing | same | Pass |
| UI-16 | dashboard, 85.00 GREEN | green arc + green spent line; no hint line | same | Pass |
| UI-17 | dashboard, /health-score 500 | "Couldn't load your Health Score." + Retry; balance still shown | same | Pass |
| UI-18 | first load 85.00, change → 19.00, change → 19.00 | no message; "Health Score: 19.00 (−66.00)" + red arc; "(no change)"; 3 GETs | same | Pass |

## Full runs

| Run | Result |
|---|---|
| pytest, full suite, run 1 | 177 passed, 1 skipped (HA16 latency, gated) in 12 min 49 s |
| pytest, full suite, run 2 | 177 passed, 1 skipped in 13 min 48 s (identical) |
| flutter test, run 1 / run 2 | 97 passed / 97 passed |

## Manual (Edge, from the user's report)

User checked in Edge on 2026-12-11: "its working", and approved Step 6.3. Individual rows were not reported.

| ID | Steps | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| M-01 | Dashboard with this month's income and expenses | score = % of income left; "Spent N% of income (Rs X of Rs Y)" in the band colour | | |
| M-02 | Add an expense that moves spending past 30% of income | score drops below 70, arc turns amber, message "Health Score: N (−d)" | | |
| M-03 | Delete that expense | score goes back up | | |
| M-04 | Tap the card | details: Income / Expenses / Left, bar, messages, history | | |
