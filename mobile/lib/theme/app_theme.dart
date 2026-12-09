import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// All SmartSpend colours in one place (PLAN.md §10 / design canvas).
class AppColors {
  static const dark = Color(0xFF0B1F24);
  static const darkCard = Color(0xFF123A40);
  static const darkBorder = Color(0xFF1B4249);
  static const onDarkMuted = Color(0xFF9CC5C0);
  static const bg = Color(0xFFF3F6F6);
  static const card = Colors.white;
  static const primary = Color(0xFF0F766E);
  static const accent = Color(0xFF5EEAD4);
  static const text = Color(0xFF0F1E21);
  static const muted = Color(0xFF5B6B6E);
  static const border = Color(0xFFDDE5E5);
  static const divider = Color(0xFFEEF2F2);
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFDC2626);
  static const warning = Color(0xFFB45309);
}

class AppTheme {
  /// Space Grotesk, for headings and money amounts.
  static TextStyle heading(double size, {Color color = AppColors.text}) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
      );

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.bg,
      ),
      scaffoldBackgroundColor: AppColors.bg,
    );
    return base.copyWith(
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFCCEDE8),
      ),
    );
  }
}
