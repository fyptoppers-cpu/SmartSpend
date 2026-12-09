import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// "Rs 48,250" style formatting for whole rupees (sample UI data).
String formatRs(int value) {
  final digits = value.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return 'Rs $out';
}

/// White rounded card used on every light screen.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = AppColors.card,
    this.radius = 20,
    this.border,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final double radius;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: border,
      ),
      child: child,
    );
  }
}

/// Small coloured tag, e.g. "AI · Food 92%". Tappable when [onTap] is set.
class TagChip extends StatelessWidget {
  const TagChip(this.label,
      {super.key, required this.fg, required this.bg, this.onTap});

  final String label;
  final Color fg;
  final Color bg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
          ),
        ),
      ),
    );
  }
}

/// Rounded square with a letter, used instead of brand logos.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.letter,
      {super.key, required this.fg, required this.bg, this.size = 40});

  final String letter;
  final Color fg;
  final Color bg;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(letter,
          style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15)),
    );
  }
}

/// Colours per category (avatar + tag).
class CategoryStyle {
  const CategoryStyle(this.fg, this.bg);
  final Color fg;
  final Color bg;

  static const _map = {
    'Food': CategoryStyle(Color(0xFF9A3412), Color(0xFFFFEDD5)),
    'Transport': CategoryStyle(Color(0xFF1E40AF), Color(0xFFDBEAFE)),
    'Shopping': CategoryStyle(Color(0xFF9D174D), Color(0xFFFCE7F3)),
    'Bills': CategoryStyle(Color(0xFF92400E), Color(0xFFFEF3C7)),
    'Education': CategoryStyle(Color(0xFF3730A3), Color(0xFFE0E7FF)),
    'Other': CategoryStyle(Color(0xFF374151), Color(0xFFE5E7EB)),
    'Income': CategoryStyle(Color(0xFF166534), Color(0xFFDCFCE7)),
  };

  static CategoryStyle of(String category) => _map[category] ?? _map['Other']!;
}

/// The 6 categories confirmed in PLAN.md decision D3/D4.
const kCategories = ['Food', 'Transport', 'Shopping', 'Bills', 'Education', 'Other'];
