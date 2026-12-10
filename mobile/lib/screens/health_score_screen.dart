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

/// Health Score details (FR-10, D24): score, band, this month's income vs expenses, messages, history.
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
                  HealthGauge(score: hs.score, band: hs.band, width: 200),
                  const SizedBox(height: 10),
                  _BandChip(label: bandLabel(hs.band), color: bandColor(hs.band)),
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
                  const Text('This month', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  _AmountRow(label: 'Income', amount: hs.monthIncome, rowKey: 'row_income'),
                  _AmountRow(label: 'Expenses', amount: hs.monthExpense, rowKey: 'row_expenses'),
                  const Divider(height: 18, color: AppColors.divider),
                  _AmountRow(label: 'Left', amount: hs.left, rowKey: 'row_left', bold: true),
                  const SizedBox(height: 10),
                  if (hs.hasIncome) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        key: const Key('spent_bar'),
                        // display only: share of income spent, capped at a full bar
                        value: ((double.tryParse(hs.spentPct!) ?? 0) / 100).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: AppColors.divider,
                        color: bandColor(hs.band),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(healthSpentLine(hs),
                      key: const Key('details_spend_line'),
                      style: TextStyle(fontWeight: FontWeight.w600, color: bandColor(hs.band))),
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
                          Icon(hs.band == 'GREEN' ? Icons.check_circle_outline : Icons.info_outline,
                              size: 18, color: hs.band == 'GREEN' ? AppColors.green : AppColors.primary),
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
              'Score = share of this month\'s income you haven\'t spent. '
              'Green: 70 or more · Amber: 30 to under 70 · Red: under 30.',
              key: Key('formula_note'),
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

/// "Income  Rs 100,000.00". A negative amount (overspent) is shown as "−Rs 10,000.00" in red.
class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.amount, required this.rowKey, this.bold = false});
  final String label;
  final String amount;
  final String rowKey;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final negative = amount.startsWith('-');
    final text = negative ? formatMoney(amount.substring(1), withSign: true, negative: true) : formatMoney(amount);
    final weight = bold ? FontWeight.w700 : FontWeight.w400;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: weight))),
        Text(text,
            key: ValueKey(rowKey),
            style: TextStyle(fontWeight: weight, color: negative ? AppColors.red : AppColors.text)),
      ]),
    );
  }
}
