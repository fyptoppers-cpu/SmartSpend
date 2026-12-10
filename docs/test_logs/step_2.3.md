# Step 2.3: Delete transaction (soft delete, D23)

Branch `step-2.3-delete-transaction` (from main after 6.1 + 6.2 were merged) · 2026-12-11.
Migration `0002_tx_soft_delete` (adds `transactions.deleted_at`) applied to the dev and test DBs.

- **Backend:** `backend/tests/test_delete_transaction.py` against the real app + Supabase TEST project: **16 passed**.
  - With `test_wallet.py`: 55 passed.
  - Full suite: see the "Full runs" section.
- **Flutter:** `mobile/test/transaction_delete_test.dart` (fake server via `MockClient`): **9 passed**.
  - Whole Flutter suite run twice: **98 passed**, **98 passed**.
  - `flutter analyze`: 0 errors, 0 warnings (20 info: the existing `flutter/material.dart` deprecation notice, including in the new test file).

## Backend (DELETE /transactions/{id})

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| DT01 | income 50,000.00; expense KFC Gulberg 1,450.00; DELETE the expense | 200 `{tx_type EXPENSE, amount 1450.00, current_balance 50000.00, deleted_at}`; balance 50,000.00; list shows only the income; GET by id 404; search "kfc" 0; summary month_expense "0.00"; DB row kept with amount, merchant, category and `deleted_at` set | first run: summary returned `"0"`, not `"0.00"` (bug since Step 2.1: an empty month came back from COALESCE as integer 0) → summary now quantizes to 2 dp; then same | Pass |
| DT02 | income 50,000.00 + Eid bonus 12,500.50; DELETE the bonus | 200, tx_type INCOME, balance 50,000.00, month_income 50,000.00 | same | Pass |
| DT03 | income 25,000.00 only; DELETE it (amount = balance) | 200, balance 0.00 | same | Pass |
| DT04 | income 25,000.00, expense 0.01 (balance 24,999.99); DELETE the income | 400 INSUFFICIENT_BALANCE, message mentions "negative"; balance 24,999.99; row not deleted; still readable | same | Pass |
| DT05 | income 10,000.00, expense 6,000.00; DELETE income, then the expense, then the income | 400; 200; 200 with balance 0.00 | same | Pass |
| DT06 | income dated 2025-12-31, expense dated 2026-01-01; DELETE the expense | 200, balance 80,000.00 (any date can be deleted) | same | Pass |
| DT07 | DELETE the same expense twice | 200 then 404 NOT_FOUND; balance restored once (5,000.00) | same | Pass |
| DT08 | DELETE an income, then POST it again with the same client_ref | 409 DUPLICATE_SUBMISSION; balance 0.00 | same | Pass |
| DT09 | PATCH the category of a deleted expense | 404 | same | Pass |
| DT10 | DELETE a random UUID / "not-a-uuid" / "123" / `DELETE /transactions` | 404 NOT_FOUND / 422 / 422 / 405 | same | Pass |
| DT11 | DELETE with no token / "Bearer not.a.jwt" / ADMIN token | 401 / 401 / 403; balance and row unchanged | same | Pass |
| DT12 | user B deletes user A's expense | 404 NOT_FOUND; A's balance 7,800.00 and row unchanged; B 9,000.00 | same | Pass |
| DT13 | clock 2027-03-15. A and B: same income, Feb + Mar expenses. A also has 2 expenses + 1 Dec-2026 income, all deleted | A's and B's Health Scores identical (score, band, b, s, t, a, messages); balances both 58,000.00. Covers this month's spend, last month and the predictor's first-transaction date | same | Pass |
| DT14 | 8 threads delete the same Rs 500 expense at once | exactly 1 ok, 7 NOT_FOUND; balance 2,000.00 (restored once) | same | Pass |
| DT15 | ×3 runs: balance 1,000.00 from one income; in parallel delete that income and spend 500.00 | exactly one ok, the other INSUFFICIENT_BALANCE; final balance 0.00 or 500.00 matching the winner; equals the sum of non-deleted rows; never negative | same | Pass |
| DT16 | service called directly with user B on A's transaction id | AppError NOT_FOUND; A's balance 100.00 | same | Pass |

## Flutter (Transactions list)

| ID | Input | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| TD-01 | `deleteConfirmText` for an expense of 1450.00 and an income of 50000.00 | "Rs 1,450.00 will be added back to your balance." / "Rs 50,000.00 will be taken out of your balance. If your balance is lower than that, the delete will be refused." | same | Pass |
| TD-02 | `deletedText` for EXPENSE 50000.00 and INCOME 0.00 | "Expense deleted. Balance: Rs 50,000.00" / "Income deleted. Balance: Rs 0.00" | same | Pass |
| TD-03 | list with 1 expense + 1 income | a bin button (tooltip "Delete") on each row; hint "Tap a category tag to correct it, or the bin icon to delete" | same | Pass |
| TD-04 | tap the bin, then Cancel | dialog "Delete this expense?" with "KFC Gulberg · Rs 1,450.00 · 2026-12-10" and the balance text; no DELETE sent; row kept | same | Pass |
| TD-05 | tap the bin, then Delete | exactly 1 DELETE; snackbar "Expense deleted. Balance: Rs 50,000.00"; onChanged called once (dashboard + Health Score reload); list reloaded, row gone | same | Pass |
| TD-06 | DELETE income → 400 INSUFFICIENT_BALANCE | server message shown; onChanged not called; row and bin button still there | same | Pass |
| TD-07 | DELETE → 404 (already deleted elsewhere) | "Transaction not found." shown; list reloaded; onChanged not called | same | Pass |
| TD-08 | DELETE held in flight | the row shows a spinner instead of the bin (no second delete); other rows unaffected; exactly 1 DELETE | same | Pass |
| TD-09 | DELETE → connection error | exactly 1 DELETE (never retried); "Cannot reach the SmartSpend server…" shown; row kept | same | Pass |

## Full runs

| Run | Result |
|---|---|
| pytest, full suite, run 1 | 186 passed, 1 skipped (HA11 latency, gated as in 6.1) in 12 min 43 s |
| pytest, full suite, run 2 | not run separately: the user approved 2.3 and the next change (D24) re-runs the whole suite twice, 2.3 tests included |
| flutter test, run 1 / run 2 | 98 passed / 98 passed |

## Manual (Edge or phone, filled from the user's report)

User approved Step 2.3 on 2026-12-11 without reporting individual rows.

| ID | Steps | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| M-01 | Transactions tab → bin icon on an expense → Delete | snackbar with the new balance; row gone; dashboard balance up by that amount | | |
| M-02 | Dashboard after M-01 | "Health Score: N (±d)" message; savings line updated | | |
| M-03 | Spend part of an income, then try to delete that income | refused with the "would make the balance negative" message; nothing changes | | |
| M-04 | Bin icon → Cancel | nothing changes | | |
