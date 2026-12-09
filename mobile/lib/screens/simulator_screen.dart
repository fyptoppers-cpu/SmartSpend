import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// UI-only preview of the Pre-Purchase Simulator and Rescue Plan.
/// The demo switcher shows all three decision cards; Module 7/8 replace the
/// sample numbers with results from the backend decision engine.
class SimulatorScreen extends StatefulWidget {
  const SimulatorScreen({super.key});

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

enum _Verdict { green, yellow, red }

class _Sample {
  const _Sample(this.item, this.amount, this.title, this.reason, this.hsAfter);
  final String item;
  final int amount;
  final String title;
  final String reason;
  final int hsAfter;
}

const _samples = {
  _Verdict.green: _Sample('Headphones', 4000, 'Green light: safe to buy',
      'Fits inside your Safe-to-Spend of Rs 12,400 and keeps your score healthy.', 71),
  _Verdict.yellow: _Sample('Concert tickets', 9000, 'Yellow: affordable, but careful',
      'You can afford it, but your Health Score drops into the caution zone.', 62),
  _Verdict.red: _Sample('New phone', 35000, 'Red light: not safe right now',
      'This is Rs 22,600 more than your Safe-to-Spend (Rs 12,400) after keeping your '
          'reserve and the 2 bills due before payday.', 38),
};

class _SimulatorScreenState extends State<SimulatorScreen> {
  _Verdict _verdict = _Verdict.red;
  String? _planStatus; // null | 'accepted' | 'declined'

  void _resolvePlan(String status) {
    setState(() => _planStatus = status);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(status == 'accepted'
          ? 'Rescue Plan accepted: flexible budgets updated (demo)'
          : 'Rescue Plan declined: budgets unchanged'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = _samples[_verdict]!;
    final (Color fg, Color bg, Color border, IconData icon) = switch (_verdict) {
      _Verdict.green => (const Color(0xFF166534), const Color(0xFFF0FDF4),
          const Color(0xFFBBF7D0), Icons.check),
      _Verdict.yellow => (const Color(0xFF854D0E), const Color(0xFFFEFCE8),
          const Color(0xFFFDE68A), Icons.priority_high),
      _Verdict.red => (const Color(0xFF991B1B), const Color(0xFFFEF2F2),
          const Color(0xFFFECACA), Icons.close),
    };
    final badgeColor = switch (_verdict) {
      _Verdict.green => AppColors.green,
      _Verdict.yellow => const Color(0xFFCA8A04),
      _Verdict.red => AppColors.red,
    };

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text('Can I buy it?', style: AppTheme.heading(26)),
          const SizedBox(height: 12),
          SegmentedButton<_Verdict>(
            segments: const [
              ButtonSegment(value: _Verdict.green, label: Text('Green')),
              ButtonSegment(value: _Verdict.yellow, label: Text('Yellow')),
              ButtonSegment(value: _Verdict.red, label: Text('Red')),
            ],
            selected: {_verdict},
            onSelectionChanged: (v) => setState(() {
              _verdict = v.first;
              _planStatus = null;
            }),
          ),
          const SizedBox(height: 4),
          const Text('Demo results: the real engine arrives in Module 7',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),

          // Planned purchase
          AppCard(
            radius: 18,
            child: Row(
              children: [
                InitialAvatar('S',
                    fg: CategoryStyle.of('Shopping').fg, bg: CategoryStyle.of('Shopping').bg),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.item,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      const Text('Shopping · planned today',
                          style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
                Text(formatRs(s.amount), style: AppTheme.heading(18)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Decision card
          AppCard(
            radius: 18,
            color: bg,
            border: Border.all(color: border),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                        radius: 15,
                        backgroundColor: badgeColor,
                        child: Icon(icon, size: 18, color: Colors.white)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(s.title,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: fg)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(s.reason, style: TextStyle(fontSize: 13, height: 1.45, color: fg)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(child: _ScoreBox(label: 'Health now', value: 74)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _ScoreBox(
                            label: 'After purchase', value: s.hsAfter, color: badgeColor)),
                  ],
                ),
              ],
            ),
          ),

          if (_verdict == _Verdict.red) ...[
            const SizedBox(height: 12),
            _RescuePlanCard(status: _planStatus, onResolve: _resolvePlan),
          ],
        ],
      ),
    );
  }
}

class _ScoreBox extends StatelessWidget {
  const _ScoreBox({required this.label, required this.value, this.color = AppColors.text});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration:
          BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          Text('$value',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

class _RescuePlanCard extends StatelessWidget {
  const _RescuePlanCard({required this.status, required this.onResolve});

  final String? status;
  final void Function(String) onResolve;

  // Greedy cuts (largest available first) covering the Rs 22,600 shortfall.
  static const _cuts = [
    ('Shopping', 12000, 12000),
    ('Food', 9500, 9500),
    ('Transport', 4000, 1100),
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SmartSpend Rescue Plan', style: AppTheme.heading(18)),
          const SizedBox(height: 4),
          const Text('Cover the Rs 22,600 gap by trimming flexible budgets, largest first.',
              style: TextStyle(fontSize: 13, color: Color(0xFF4B5B5E))),
          const SizedBox(height: 12),
          for (final (name, available, cut) in _cuts)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        Text('of ${formatRs(available)} left',
                            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  Text('−${formatRs(cut)}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.warning)),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
                color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
            child: const Row(
              children: [
                Icon(Icons.shield_outlined, size: 18, color: Color(0xFF15803D)),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Untouched: Bills, Education and your emergency reserve.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF14532D))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (status == null)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                        onPressed: () => onResolve('declined'), child: const Text('Decline')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                        onPressed: () => onResolve('accepted'),
                        child: const Text('Accept plan')),
                  ),
                ),
              ],
            )
          else
            Text(status == 'accepted' ? 'Plan accepted' : 'Plan declined',
                style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
        ],
      ),
    );
  }
}
