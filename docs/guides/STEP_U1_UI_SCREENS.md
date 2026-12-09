# Step U.1: Build the UI screens first (sample data, no backend yet)

You get the 4 designed screens running on the Android emulator: Welcome → Dashboard, Transactions, Simulator, plus Analytics and Assistant placeholders, with a working bottom bar.
Everything uses **sample data**. Later steps swap that data for real API calls without redesigning anything.

## 1. Create the Flutter project (once)
In PowerShell:
```powershell
cd C:\dev\smartspend-ai
flutter create --org com.smartspend --project-name smartspend_mobile --platforms android,ios mobile
cd mobile
flutter pub add google_fonts
```
`google_fonts` provides the Space Grotesk and Inter fonts from the design. It downloads them the first time the app runs, so the emulator needs internet.

## 2. Copy the code
1. Delete everything inside `mobile\lib\`, and delete `mobile\test\widget_test.dart` (it tests the template's counter app, which no longer exists).
2. Copy the `lib` folder from the zip into `mobile\`. You should end up with:
```
mobile\lib\main.dart
mobile\lib\theme\app_theme.dart
mobile\lib\widgets\common.dart
mobile\lib\widgets\health_gauge.dart
mobile\lib\screens\welcome_screen.dart
mobile\lib\screens\home_shell.dart
mobile\lib\screens\dashboard_screen.dart
mobile\lib\screens\transactions_screen.dart
mobile\lib\screens\simulator_screen.dart
mobile\lib\screens\placeholder_screen.dart
```

## 3. Run it
1. Start the emulator (Android Studio → Device Manager → ▶).
2. Run:
```powershell
flutter analyze     # no "error" lines allowed (blue "info" hints are OK)
flutter run
```
While it runs: `r` = hot reload (after you edit code), `R` = full restart, `q` = quit.

## 4. What each file does (for learning)
| File | Job |
|---|---|
| main.dart | Starts the app and applies the theme |
| theme/app_theme.dart | All colours and fonts in one place; change a colour here and it changes everywhere |
| widgets/common.dart | Reusable pieces: cards, tags, letter avatars, Rs formatting, the 6 categories |
| widgets/health_gauge.dart | The semicircle 0–100 score; colour follows ≥70 / 40–69 / <40 |
| screens/home_shell.dart | The bottom navigation bar that switches between the 5 tabs |
| screens/*_screen.dart | One file per screen |

## 5. Tests: run them on the emulator and write the results in `docs/test_logs/step_U1.md`
Note: there are no automated widget tests in this step. `google_fonts` tries to download fonts during `flutter test`, which fails offline. Step 0.3 adds proper tests with bundled fonts.

## 6. If something fails
| Problem | Fix |
|---|---|
| `Target of URI doesn't exist: package:google_fonts` | You skipped `flutter pub add google_fonts` (run it inside `mobile`) |
| Errors in `test/widget_test.dart` | Delete that file (step 2.1) |
| Fonts look plain | The emulator has no internet; the layout still works |
| `Dart SDK version` / pattern syntax errors | Your Flutter is too old: run `flutter upgrade` (the code needs Dart 3) |
| Yellow-black overflow stripes | Note which screen and size, and report it as a failed test |

## Next
U.1 done → Step 0.2 (connect the backend + database, `STEP_0.2_CONNECT.md`). In that guide, **skip Part C3** (don't replace main.dart; it would delete these screens). Step 0.3 then adds the connection banner to this shell.
