import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// All SmartSpend colours in one place. Palette: Warm Espresso #1C1917,
/// Terracotta Clay #C2410C, Warm Sand #FDBA74, Soft Ivory #FAF8F5.
class AppColors {
  static const dark = Color(0xFF1C1917); // Warm Espresso
  static const darkCard = Color(0xFF292524);
  static const darkBorder = Color(0xFF3F3833);
  static const onDarkMuted = Color(0xFFD6C6B6);
  static const bg = Color(0xFFFAF8F5); // Soft Ivory
  static const card = Colors.white;
  static const primary = Color(0xFFC2410C); // Terracotta Clay
  static const primaryDark = Color(0xFF9A3412);
  static const primarySoft = Color(0xFFFDE8D7); // terracotta tint for chips/avatars
  static const accent = Color(0xFFFDBA74); // Warm Sand
  static const text = Color(0xFF1C1917);
  static const muted = Color(0xFF78716C);
  static const border = Color(0xFFE7E0D8);
  static const divider = Color(0xFFF1ECE6);
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFDC2626);
  static const warning = Color(0xFFB45309);
}

class AppTheme {
  /// Brand display font (all caps, bundled in assets/fonts). Free version: no lowercase,
  /// so it is used only for headings, the brand and money amounts; body text stays Inter.
  static const displayFont = 'LemonMilk';

  /// Lemon Milk for headings and money amounts. It is much wider than Space Grotesk,
  /// so sizes are scaled down to keep the same line widths on small phones.
  static TextStyle heading(double size, {Color color = AppColors.text}) => TextStyle(
        fontFamily: displayFont,
        fontSize: size * 0.78,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        color: color,
      );

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        surface: AppColors.bg,
      ),
      scaffoldBackgroundColor: AppColors.bg,
    );
    return base.copyWith(
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        titleTextStyle: TextStyle(
            fontFamily: displayFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primarySoft,
      ),
    );
  }
}
