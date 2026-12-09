# Test log: 30% app on the emulator (Steps 1.3, 2.2, 3.3 UI)
Tester: ______ · Date: ______ · Emulator: ______ · Backend commit: ______

| ID | Action | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| A-01 | Register with an existing email in different case | "An account with this email already exists." | | |
| A-02 | Register with password "abcdefgh" | Field error: add a digit (no request sent) | | |
| A-03 | Register valid → wallet setup shows | Cannot skip; Back arrow hidden | | |
| A-04 | Wallet setup: income "-5" / "10.555" | Field errors | | |
| A-05 | Salary date picker | Days before today are disabled; today selectable | | |
| A-06 | Close the app completely and reopen | Still logged in (token restored) | | |
| A-07 | Stop the backend, reopen the app, tap Log in | Welcome screen; the Log in screen shows "Cannot reach the SmartSpend server…" | | |
| A-08 | Wrong password | "Email or password is incorrect." | | |
| A-09 | Admin login | Admin user list; search filters; no wallet tabs | | |
| W-01 | Add income Rs 85,000 | Balance Rs 85,000.00; in-this-month updated | | |
| W-02 | Expense bigger than balance | "Not enough balance…" and the balance is unchanged | | |
| W-03 | Expense exactly = balance | Saved; balance Rs 0.00 | | |
| W-04 | Tap Save twice very fast | Only ONE transaction appears | | |
| W-05 | Amount "0", "abc", "10.555", "10000001" | Field errors | | |
| W-06 | Merchant "'; DROP TABLE transactions;--" | Saved and shown exactly as typed | | |
| W-07 | Date picker | Future dates disabled | | |
| W-08 | Search "kfc" (any case), then "%" | Only KFC rows; "%" matches only merchants containing % | | |
| W-09 | Filter Income / Expense / All | Correct rows | | |
| W-10 | More than 20 transactions | "Load more" appears and loads the rest | | |
| W-11 | Pull to refresh on each tab | Reloads without errors | | |
| C-01 | Expense "KFC Gulberg", Let AI decide | AI · Food with % | | |
| C-02 | Expense "ZRK Traders 2291", Let AI decide | Asked to choose; saved as Other until chosen | | |
| C-03 | Pick "Keep Other" | Tag becomes "You set · Other" (question cleared) | | |
| C-04 | Tap an AI tag → choose Bills | Tag "You set · Bills"; row appears in Supabase `category_overrides` | | |
| C-05 | Expense with a manual category | Tag "You set · <category>" | | |
| C-06 | Leave the app idle for 61 minutes, then act | Back to login with "session expired" | | |
