import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Semicircle 0–100 Spending Health Score gauge.
/// Colour follows the SRDS thresholds: ≥70 green, 40–69 warning, <40 red.
class HealthGauge extends StatelessWidget {
  const HealthGauge({super.key, required this.score});

  final int score;

  Color get _color => score >= 70
      ? AppColors.green
      : score >= 40
          ? AppColors.warning
          : AppColors.red;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Health score $score out of 100',
      child: SizedBox(
        width: 120,
        height: 72,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            CustomPaint(
              size: const Size(120, 72),
              painter: _GaugePainter(score / 100, _color),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('$score', style: AppTheme.heading(26)),
            ),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final diameter = size.width - stroke;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, diameter, diameter);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, math.pi, math.pi, false, arc(const Color(0xFFE3ECEB)));
    canvas.drawArc(
        rect, math.pi, math.pi * value.clamp(0.0, 1.0), false, arc(color));
  }

  @override
  bool shouldRepaint(_GaugePainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}
