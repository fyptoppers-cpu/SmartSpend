import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../theme/app_theme.dart';

/// Colour for a Health Score band from the server (GREEN / YELLOW / RED).
/// The band is decided by the backend (D20 h); the app never re-applies the 70/40 thresholds.
Color bandColor(String band) => switch (band) {
      'GREEN' => AppColors.green,
      'YELLOW' => AppColors.warning,
      _ => AppColors.red,
    };

/// Short label for a band: "Green", "Yellow", "Red".
String bandLabel(String band) => switch (band) {
      'GREEN' => 'Green',
      'YELLOW' => 'Yellow',
      _ => 'Red',
    };

/// Semicircle 0–100 Spending Health Score gauge (FR-10).
/// [score] is the API's decimal string, e.g. "93.33"; it is parsed only to draw the arc.
class HealthGauge extends StatelessWidget {
  const HealthGauge(
      {super.key, required this.score, required this.band, this.width = 120, this.color, this.statusLabel});

  final String score;
  final String band;
  final double width;

  /// D22: arc colour / status word when savings overrides the band (see [displayColor]).
  final Color? color;
  final String? statusLabel;

  @override
  Widget build(BuildContext context) {
    final value = (double.tryParse(score) ?? 0) / 100;
    final height = width * 0.6;
    return Semantics(
      label: 'Health score $score out of 100, ${statusLabel ?? bandLabel(band)}',
      excludeSemantics: true, // the label already says the score; don't read the number twice
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            CustomPaint(
              key: const Key('health_gauge_arc'),
              size: Size(width, height),
              painter: GaugePainter(value, color ?? bandColor(band), stroke: width / 10),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: width / 30),
              child: Text(score, style: AppTheme.heading(width / 4.6)),
            ),
          ],
        ),
      ),
    );
  }
}

class GaugePainter extends CustomPainter {
  GaugePainter(this.value, this.color, {this.stroke = 12});

  final double value;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final diameter = size.width - stroke;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, diameter, diameter);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, math.pi, math.pi, false, arc(AppColors.divider));
    canvas.drawArc(rect, math.pi, math.pi * value.clamp(0.0, 1.0), false, arc(color));
  }

  @override
  bool shouldRepaint(GaugePainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color || oldDelegate.stroke != stroke;
}

/// D21 colour for the savings part: red below 10%, amber 10%–<20%, green 20%+, muted if no income.
Color savingsColor(SavingsLevel level) => switch (level) {
      SavingsLevel.low => AppColors.red,
      SavingsLevel.medium => AppColors.warning,
      SavingsLevel.good => AppColors.green,
      SavingsLevel.none => AppColors.muted,
    };

// ---------- D22 (user, 2026-12-11): gauge colour also follows the savings level ----------
// The arc colour and status word take the MORE SERIOUS of the official band (from the score,
// SRDS 70/40) and the D21 savings level. The score, the stored band and the thresholds are unchanged.

int _bandSeverity(String band) => switch (band) { 'GREEN' => 0, 'YELLOW' => 1, _ => 2 };

int _savingsSeverity(SavingsLevel l) => switch (l) {
      SavingsLevel.low => 2,
      SavingsLevel.medium => 1,
      _ => 0, // good, or no income set: no override
    };

/// True when low savings makes the gauge look worse than the official band.
bool savingsOverridesBand(HealthScore h) => _savingsSeverity(savingsLevel(h)) > _bandSeverity(h.band);

/// Arc / status colour shown to the user.
Color displayColor(HealthScore h) =>
    savingsOverridesBand(h) ? savingsColor(savingsLevel(h)) : bandColor(h.band);

/// Status word: the band name, or the savings reason when savings overrides it.
String displayLabel(HealthScore h) {
  if (!savingsOverridesBand(h)) return bandLabel(h.band);
  return savingsLevel(h) == SavingsLevel.low ? 'Low savings' : 'Savings below target';
}
