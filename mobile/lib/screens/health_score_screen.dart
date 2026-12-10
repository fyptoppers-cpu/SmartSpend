import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/health_gauge.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "11 Dec, 2:05 PM" in the phone's local time.
String formatStamp(DateTime t) {
  final l = t.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '${l.day} ${_months[l.month - 1]}, $h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'AM' : 'PM'}';
}

const _componentOrder = ['budget', 'savings', 'trend', 'anomaly'];
const _componentTitles = {
  'budget': 'Budget adherence',
  'savings': 'Savings rate',
  'trend': 'Spending trend',
  'anomaly': 'Unusual transactions',
};

/// Health Score details (FR-10): score, band, what's affecting it, the four components and history.
/// Opens with the score the dashboard already loaded (no extra log row); pull to refresh recomputes.
class HealthScoreScreen extends StatefulWidget {
  const HealthScoreScreen({super.key, required this.initial});

  final HealthScore initial;

  @override
  State<HealthScoreScreen> createState() => _HealthScoreScreenState();
}

class _HealthScoreScreenState extends State<HealthScoreScreen> {
  late HealthScore _hs = widget.initial;
  List<HealthHistoryItem>? _history;
  String? _historyError;
  String? _refreshError;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final res = await context.read<Session>().api.get('/health-score/history', query: {'limit': '10'});
      if (!mounted) return;
      setState(() {
        _history = (res as List).map((e) => HealthHistoryItem.fromJson(e as Map<String, dynamic>)).toList();
        _historyError = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _historyError = e.message);
    }
  }

  Future<void> _refresh() async {
    try {
      final res = await context.read<Session>().api.get('/health-score');
      if (!mounted) return;
      setState(() {
        _hs = HealthScore.fromJson(res as Map<String, dynamic>);
        _refreshError = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _refreshError = e.message);
    }
    await _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final hs = _hs;
    return Scaffold(
      appBar: AppBar(title: const Text('Health Score')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(), // pull-to-refresh works even when it all fits
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            if (_refreshError != null) _ErrorBanner(message: _refreshError!, onRetry: _refresh),
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  HealthGauge(
                      score: hs.score,
                      band: hs.band,
                      width: 200,
                      color: displayColor(hs),
                      statusLabel: displayLabel(hs)),
                  const SizedBox(height: 10),
                  _BandChip(label: displayLabel(hs), color: displayColor(hs)),
                  if (savingsOverridesBand(hs)) ...[
                    const SizedBox(height: 4),
                    Text('Score band: ${bandLabel(hs.band)}',
                        key: const Key('official_band'),
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                  const SizedBox(height: 8),
                  Text('Updated ${formatStamp(hs.computedAt)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("What's affecting your score",
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  for (final m in hs.messages)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(hs.weakest == null ? Icons.check_circle_outline : Icons.info_outline,
                              size: 18, color: hs.weakest == null ? AppColors.green : AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(m)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Score breakdown', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  for (final key in _componentOrder)
                    if (hs.components[key] != null)
                      _ComponentRow(
                        component: hs.components[key]!,
                        weakest: hs.weakest == key,
                        // D21: the savings part has its own red/amber/green
                        levelColor: key == 'savings' ? savingsColor(savingsLevel(hs)) : null,
                      ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Recent scores', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  if (_historyError != null)
                    Row(children: [
                      Expanded(child: Text(_historyError!, style: const TextStyle(color: AppColors.red))),
                      TextButton(onPressed: _loadHistory, child: const Text('Retry')),
                    ])
                  else if (_history == null)
                    const Padding(
                        padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
                  else if (_history!.isEmpty)
                    const Text('No scores yet.', style: TextStyle(color: AppColors.muted))
                  else
                    for (final h in _history!)
                      Padding(
                        key: ValueKey('history_${h.id}'),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: bandColor(h.band), shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(formatStamp(h.computedAt),
                                  style: const TextStyle(color: AppColors.muted)),
                            ),
                            Text(h.score, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Spending trend uses your 3-month average until the AI forecaster arrives in Module 5.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _BandChip extends StatelessWidget {
  const _BandChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      key: const Key('band_chip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: c, fontWeight: FontWeight.w700)),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        color: const Color(0xFFFEF2F2),
        child: Row(children: [
          const Icon(Icons.cloud_off, color: AppColors.red),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ]),
      ),
    );
  }
}

/// One component: title, points earned out of its weight, a bar, and one plain detail line
/// built only from the numbers the API returned.
class _ComponentRow extends StatelessWidget {
  const _ComponentRow({required this.component, required this.weakest, this.levelColor});

  final HealthComponent component;
  final bool weakest;
  final Color? levelColor; // D21 colour (savings only)

  String get _detail {
    final r = component.raw;
    switch (component.key) {
      case 'budget':
        final over = (r['overspent'] as List?) ?? const [];
        if (r['total_budget'] == '0.00' && over.isEmpty) return 'No budgets set for this month';
        if (over.isEmpty) return 'Within all budgets';
        return 'Over budget: ${over.map((o) => (o as Map)['category']).join(', ')}';
      case 'savings':
        if (r['income'] == '0.00') return 'No monthly income set';
        return 'Saving ${formatFractionPct(r['savings_rate'].toString())} of income (target ${formatFractionPct(r['target'].toString())})';
      case 'trend':
        if (r['last_month'] == '0.00') return 'No spending last month to compare';
        return 'Forecast ${formatMoney(r['predicted'].toString())} vs ${formatMoney(r['last_month'].toString())} last month';
      default:
        return '${r['anomalous']} of ${r['total']} expenses this month';
    }
  }


  @override
  Widget build(BuildContext context) {
    final earned = double.tryParse(component.weightedPoints) ?? 0;
    final max = double.tryParse(component.maxPoints) ?? 1;
    return Padding(
      key: ValueKey('component_${component.key}'),
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(_componentTitles[component.key] ?? component.key,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Text('${component.weightedPoints} / ${component.maxPoints}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : (earned / max).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppColors.divider,
              color: levelColor ?? (weakest ? AppColors.primary : AppColors.green),
            ),
          ),
          const SizedBox(height: 4),
          Text(_detail,
              key: ValueKey('component_detail_${component.key}'),
              style: TextStyle(fontSize: 12, color: levelColor ?? AppColors.muted)),
          if (weakest) ...[
            const SizedBox(height: 6),
            const TagChip('Needs attention', fg: AppColors.primaryDark, bg: AppColors.primarySoft),
          ],
        ],
      ),
    );
  }
}
