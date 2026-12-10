# Step 6.2 — Health Score gauge + details screen (FR-10)

Branch `step-6.2-health-ui` (from `step-6.1-health-score`) · 2026-12-11.
Automated: `mobile/test/health_score_ui_test.dart` (fake server via `MockClient`, no network): **24 passed** (14 + 4 follow-up A/B + 3 D21 + 3 D22).
Whole Flutter suite run twice: **89 passed**, **89 passed** (identical). `flutter analyze`: 0 errors, 0 warnings (19 info, all the existing `flutter/material.dart` deprecation notice).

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
| UI-15 | `healthChangeText` 100.00→87.50, 87.50→100.00, same, 75.00→74.99, 39.99→40.00 | "(−12.50)", "(+12.50)", "(no change)", "(−0.01)", "(+0.01)" (integer hundredths, no floats) | same | Pass |
| UI-16 | `healthSpendLine` with savings_rate 0.6300, spend 37000.00; and income 0 | "Saving 63% of income this month · Rs 37,000.00 spent"; "Rs 37,000.00 spent this month · set your income to score savings" | same | Pass |
| UI-17 | dashboard card | live savings line shown under the top message | same | Pass |
| UI-18 | dashboard first load, then refreshTick 1 (score 87.50), then tick 2 (same score) | no message on first load; "Health Score: 87.50 (−12.50)"; "Health Score: 87.50 (no change)"; 3 `GET /health-score` | first run: `ScaffoldMessenger` looked up during `initState` (assertion) → lookup moved after the await; then Pass | Pass |
| UI-19 | `savingsLevel` at 0.0000, 0.0500, 0.0999, 0.1000, 0.1999, 0.2000, 0.6300, 1.0000; income 0 | low, low, low, medium, medium, good, good, good; none (D21) | same | Pass |
| UI-20 | dashboard, savings 5%, score 81.25 GREEN | savings line red; arc red; status "Low savings"; score text 81.25 | Originally asserted "arc stays green" (D21). Requirement reversed by the user (D22) → test updated, now Pass | Pass |
| UI-21 | details, savings 10% | savings bar + detail amber; Budget (weakest) keeps primary; Trend green | same | Pass |
| UI-22 | D22 combinations: GREEN+63%, GREEN+20%, GREEN+19.99%, GREEN+10%, GREEN+9.99%, GREEN+5%, YELLOW+15%, YELLOW+5%, RED+15%, RED+63%, no income | green/Green; green/Green; amber/Savings below target; amber; red/Low savings; red; amber/Yellow; red/Low savings; red/Red; red/Red; green/Green | same | Pass |
| UI-23 | details, GREEN band, savings 10% | amber arc, chip "Savings below target", "Score band: Green", semantics label updated | same | Pass |
| UI-24 | details, GREEN band, savings 63% | green arc, no "Score band" line | same | Pass |

## Manual (on a phone or emulator against the local Step 6.1 backend)

| ID | Action | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| M-01 | New user, set income 100,000, no expenses → Dashboard | Card: 100.00, "Green", "All four areas are on track." | | |
| M-02 | Add expenses totalling 90,000 this month → back to Dashboard | Card refreshes to 87.50 Green, "You're saving 10% of income; the target is 20%" | | |
| M-03 | Tap the card | Details: big gauge, chip, messages, 4 rows (Savings marked "Needs attention"), recent scores newest first | | |
| M-04 | Pull down on details | Score recomputes; a new row appears at the top of Recent scores | | |
| M-05 | Stop the backend, pull to refresh on Dashboard | Health card shows "Couldn't load…" + Retry; rest of the dashboard behaves as before | | |
| M-06 | 360 px-wide phone, largest system font | No yellow/black overflow stripes on the card or details | | |

## User follow-up (2026-12-11, Edge on the dev DB)
User report: "the Health Score doesn't update when I add expenses / change the balance".
Finding (backend log + health_score_logs): the app DID re-fetch after every change; scores were 100.00 because spend 0 → 10,000 → 40,000 on income 100,000 keeps the savings rate (100% → 90% → 60%) above the 20% target, so S stays capped at 1 (SRDS §5.6.3). The wallet balance is not an HS input; changing that is a spec change (not done).
User chose A + B: (A) live line on the card "Saving X% of income this month · Rs Y spent"; (B) after each data change a message "Health Score: N (±d)" / "(no change)", queued after the add screen's own message. Tests UI-15..18.

## User follow-up 2 (2026-12-11)
1. "Gauge is green at 5% savings": correct per SRDS (5% → S 0.25 → 6.25 of 25 pts; no budgets/history → 81.25). User chose D21: colour the savings part red < 10%, amber 10–<20%, green ≥ 20%; overall gauge unchanged. Tests UI-19..21.
2. "No way to delete an expense": not in FR-04..06. User chose a separate step after 6.2 approval, soft delete → TRACK 2.3 (planned).

## User follow-up 3 (2026-12-11, screenshot)
"Green arc at 81.25 contradicts the red savings line": user asked for the arc to follow the savings colours. D22: arc + status word = more serious of band and savings level; official band still shown on details ("Score band: Green"); score/band/thresholds unchanged. UI-20 updated (requirement reversed), UI-22..24 added.
