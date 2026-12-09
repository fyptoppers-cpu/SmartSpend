# Test log: Step U.1 (UI screens with sample data)
Tester: ______ · Date: ______ · Emulator: ______ (API __)

| ID | Action | Expected | Actual | Pass/Fail |
|---|---|---|---|---|
| U1-01 | `flutter analyze` | No errors (info hints OK) | | |
| U1-02 | Launch app | Dark Welcome screen, fonts load, no overflow stripes | | |
| U1-03 | Tap "Create account" | Dashboard opens; Back does NOT return to Welcome | | |
| U1-04 | Dashboard | Balance Rs 48,250.00, Safe-to-Spend Rs 12,400, gauge 74 in green, 2 bills | | |
| U1-05 | Tap "Can I buy it?" | Switches to the Simulator tab (bottom bar highlights it) | | |
| U1-06 | Tap each of the 5 bottom tabs | Each opens; Analytics/Assistant show placeholders | | |
| U1-07 | Transactions → type "kfc" | Only KFC Gulberg shown (search is case-insensitive) | | |
| U1-08 | Search "zzzz" | "No transactions match your search." and no crash | | |
| U1-09 | Search "  kfc  " (spaces) | KFC still found (spaces trimmed) | | |
| U1-10 | Filter Income / Expense / All | Only salary / only expenses / all 5 | | |
| U1-11 | Tap the "Other · Confirm category" tag → pick Bills | Tag becomes "You set · Bills", avatar "B" | | |
| U1-12 | Open the category sheet, then dismiss it by swiping down | Nothing changes, no crash | | |
| U1-13 | Simulator: Green / Yellow / Red | 3 different cards; Rescue Plan only on Red | | |
| U1-14 | Red → Accept plan | Snackbar + "Plan accepted"; buttons hidden | | |
| U1-15 | Switch to Green then back to Red | Plan buttons appear again (state reset) | | |
| U1-16 | Rescue cuts add up | 12,000 + 9,500 + 1,100 = 22,600 = the shortfall shown | | |
| U1-17 | Rotate emulator to landscape on each screen | Content scrolls, no overflow stripes | | |
| U1-18 | Settings → Display → Font size Largest, reopen the app | Text wraps, no overflow stripes (accessibility) | | |
| U1-19 | Turn on Dark theme in system settings | App stays light (only the light theme is designed) | | |
| U1-20 | Switch tabs after typing a search | The search text is kept (IndexedStack keeps state) | | |
