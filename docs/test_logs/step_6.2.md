# Step 6.2 — Health Score gauge + details screen (FR-10)

Branch `step-6.2-health-ui` (from `step-6.1-health-score`) · 2026-12-11.
Automated: `mobile/test/health_score_ui_test.dart` (fake server via `MockClient`, no network): **14 passed**.
Whole Flutter suite run twice: **79 passed**, **79 passed** (identical). `flutter analyze`: 0 errors, 0 warnings (19 info, all the existing `flutter/material.dart` deprecation notice).

## Automated

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| UI-01 | `HealthScore.fromJson` on the 6.1 HA01 response shape | strings kept ("93.33", "0.8571", …); 4 components; max points 35/25/20/20; weakest "budget"; month "2026-12-01" | same | Pass |
| UI-02 | explanation with `weakest: null` | parses, weakest null | same | Pass |
| UI-03 | `HealthHistoryItem.fromJson` | id, score, band kept | same | Pass |
| UI-04 | gauge "70.00" GREEN | green arc, text "70.00", one semantics label "Health score 70.00 out of 100, Green" | first run: semantics label not found (score text merged into it) → fixed with `excludeSemantics`; then Pass | Pass |
| UI-05 | gauge "69.99" YELLOW | amber arc | same | Pass |
| UI-06 | gauge "40.00" YELLOW | amber arc | same | Pass |
| UI-07 | gauge "39.99" RED | red arc | same | Pass |
| UI-08 | gauge "75.00" with band RED | red arc (server band wins, no client thresholds) | same | Pass |
| UI-09 | details screen, HA01 data + 2 history items | score, "Green" chip, both messages, 30.00/35, 25.00/25, 18.33/20, 20.00/20, detail lines, "Needs attention" only on Budget, history newest first; only `GET /health-score/history` called (no extra log row) | first run: component header row overflowed → title made flexible, chip moved under the bar; then Pass | Pass |
| UI-10 | details, all on track (100.00, weakest null), empty history | "All four areas are on track.", tick icon, no "Needs attention", "No scores yet." | same | Pass |
| UI-11 | details, history → HTTP 500 | error text + Retry, score still shown, exactly 1 call (HTTP errors are not retried) | same | Pass |
| UI-12 | details, pull to refresh, server now 65.00 YELLOW | exactly 1 `GET /health-score`, chip "Yellow", amber arc | first run: refresh never fired, list not scrollable when content fits → `AlwaysScrollableScrollPhysics` added; test's pull was also too short for the 2400 px test view (now 1000 px); then Pass | Pass |
| UI-13 | dashboard with summary + health | card shows 93.33, "Green", top message; 1 `GET /health-score`; tap opens details without recomputing | first run: loading row overflowed (no `Expanded`) → fixed; then Pass | Pass |
| UI-14 | dashboard, `/health-score` → 500 | "Couldn't load your Health Score." + Retry; balance Rs 163,000.00 still shown; no gauge | same | Pass |

## Manual (on a phone or emulator against the local Step 6.1 backend)

| ID | Action | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| M-01 | New user, set income 100,000, no expenses → Dashboard | Card: 100.00, "Green", "All four areas are on track." | | |
| M-02 | Add expenses totalling 90,000 this month → back to Dashboard | Card refreshes to 87.50 Green, "You're saving 10% of income; the target is 20%" | | |
| M-03 | Tap the card | Details: big gauge, chip, messages, 4 rows (Savings marked "Needs attention"), recent scores newest first | | |
| M-04 | Pull down on details | Score recomputes; a new row appears at the top of Recent scores | | |
| M-05 | Stop the backend, pull to refresh on Dashboard | Health card shows "Couldn't load…" + Retry; rest of the dashboard behaves as before | | |
| M-06 | 360 px-wide phone, largest system font | No yellow/black overflow stripes on the card or details | | |
