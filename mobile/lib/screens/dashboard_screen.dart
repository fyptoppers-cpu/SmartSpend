import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/health_gauge.dart';
import 'add_transaction_screen.dart';
import 'health_score_screen.dart';
import 'profile_screen.dart';

/// Live dashboard (FR-06, FR-10): balance, this month's totals, days to salary, latest transactions,
/// Health Score gauge. Safe-to-Spend (Module 7) and bills (Step B.1) show "coming soon".
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onSimulate, required this.onChanged, required this.refreshTick});

  final VoidCallback onSimulate;
  final VoidCallback onChanged; // tells the shell that data changed (other tabs reload)
  final int refreshTick;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  WalletSummary? _summary;
  List<TxItem> _recent = [];
  String? _error;
  bool _loading = true;
  HealthScore? _health;
  String? _healthError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DashboardScreen old) {
    super.didUpdateWidget(old);
    // data changed (income, expense, category): reload and announce the re-checked score
    if (old.refreshTick != widget.refreshTick) _load(announce: true);
  }

  Future<void> _load({bool announce = false}) async {
    final api = context.read<Session>().api;
    final health = _loadHealth(announce: announce); // independent: a failure never hides the balance
    try {
      final results = await Future.wait([
        api.get('/wallet/summary'),
        api.get('/transactions', query: {'page_size': '3'}),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = WalletSummary.fromJson(results[0] as Map<String, dynamic>);
        _recent = ((results[1] as Map)['items'] as List)
            .map((e) => TxItem.fromJson(e as Map<String, dynamic>))
            .toList();
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    await health;
  }

  Future<void> _loadHealth({bool announce = false}) async {
    final before = _health;
    try {
      final res = await context.read<Session>().api.get('/health-score');
      if (!mounted) return;
      final now = HealthScore.fromJson(res as Map<String, dynamic>);
      setState(() {
        _health = now;
        _healthError = null;
      });
      // Queued (not replacing) so the add screen's "Saved" / "AI: Food" message still shows first.
      if (announce && before != null) {
        // looked up here (after the await), never during initState
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          key: const Key('health_change_snackbar'),
          content: Text(healthChangeText(before.score, now.score)),
          duration: const Duration(seconds: 3),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _healthError = e.message);
    }
  }

  Future<void> _add(bool income) async {
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => AddTransactionScreen(income: income)));
    if (saved == true) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    final s = _summary;
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good morning,' : (hour < 17 ? 'Good afternoon,' : 'Good evening,');

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Row(
              children: [
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () async {
                    final changed = await Navigator.of(context)
                        .push<bool>(MaterialPageRoute(builder: (_) => const ProfileScreen()));
                    if (changed == true) widget.onChanged();
                  },
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: AppColors.primarySoft,
                    child: Text(user?.initials ?? '?',
                        style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(greeting, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                      Text(user?.fullName.split(' ').first ?? '',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_error != null)
              AppCard(
                color: const Color(0xFFFEF2F2),
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: AppColors.red),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_error!)),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ]),
              ),
            if (_loading && s == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (s != null) ...[
              AppCard(
                color: AppColors.dark,
                radius: 22,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Wallet balance', style: TextStyle(fontSize: 13, color: AppColors.onDarkMuted)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatMoney(s.balance), style: AppTheme.heading(34, color: Colors.white)),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _DarkTile(
                            label: 'Safe-to-Spend',
                            value: s.safeToSpend == null ? 'Module 7' : formatMoney(s.safeToSpend!),
                            valueColor: AppColors.accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DarkTile(
                            label: 'Next salary',
                            value: s.daysToSalary == null
                                ? 'Not set'
                                : s.daysToSalary == 0
                                    ? 'Today'
                                    : 'in ${s.daysToSalary} day${s.daysToSalary == 1 ? '' : 's'}',
                            valueColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _MonthTile(label: 'In this month', value: formatMoney(s.monthIncome), color: const Color(0xFF15803D))),
                  const SizedBox(width: 10),
                  Expanded(child: _MonthTile(label: 'Out this month', value: formatMoney(s.monthExpense), color: AppColors.text)),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _QuickAction(icon: Icons.add, label: 'Add income', onTap: () => _add(true))),
                const SizedBox(width: 10),
                Expanded(child: _QuickAction(icon: Icons.remove, label: 'Add expense', onTap: () => _add(false))),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickAction(
                      icon: Icons.task_alt, label: 'Can I buy it?', primary: true, onTap: widget.onSimulate),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Latest activity', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  if (_recent.isEmpty && !_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No transactions yet. Add your income first.',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                  for (final t in _recent)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: InitialAvatar(t.isIncome ? '+' : (t.category?.name ?? 'O')[0],
                          fg: CategoryStyle.of(t.isIncome ? 'Income' : t.category?.name ?? 'Other').fg,
                          bg: CategoryStyle.of(t.isIncome ? 'Income' : t.category?.name ?? 'Other').bg),
                      title: Text(t.merchant, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(t.isIncome ? 'Income' : t.category?.name ?? ''),
                      trailing: Text(formatMoney(t.amount, withSign: true, negative: !t.isIncome),
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: t.isIncome ? const Color(0xFF15803D) : AppColors.text)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _HealthCard(
              health: _health,
              error: _healthError,
              onRetry: _loadHealth,
              onOpen: (h) => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => HealthScoreScreen(initial: h))),
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkTile extends StatelessWidget {
  const _DarkTile({required this.label, required this.value, required this.valueColor});
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: AppColors.darkCard, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.onDarkMuted)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: valueColor)),
          ),
        ],
      ),
    );
  }
}

class _MonthTile extends StatelessWidget {
  const _MonthTile({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap, this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.white : AppColors.text;
    return Material(
      color: primary ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Icon(icon, color: primary ? Colors.white : AppColors.primary),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashboard Health Score card (FR-10): gauge, band, the top message; tap for details.
class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.health, required this.error, required this.onRetry, required this.onOpen});

  final HealthScore? health;
  final String? error;
  final VoidCallback onRetry;
  final void Function(HealthScore) onOpen;

  @override
  Widget build(BuildContext context) {
    final h = health;
    if (h == null) {
      return AppCard(
        key: const Key('health_card'),
        child: error == null
            ? const Row(children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 12),
                Expanded(child: Text('Calculating your Health Score…', style: TextStyle(color: AppColors.muted))),
              ])
            : Row(children: [
                const Icon(Icons.speed, color: AppColors.muted),
                const SizedBox(width: 10),
                const Expanded(child: Text("Couldn't load your Health Score.")),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ]),
      );
    }
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const Key('health_card'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => onOpen(h),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              HealthGauge(score: h.score, band: h.band, color: displayColor(h), statusLabel: displayLabel(h)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Spending Health Score', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    const SizedBox(height: 2),
                    Text(displayLabel(h), // D22: follows savings when it is the more serious signal
                        key: const Key('health_status_label'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: displayColor(h))),
                    const SizedBox(height: 4),
                    if (h.messages.isNotEmpty)
                      Text(h.messages.first, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13)),
                    if (healthSpendLine(h) != null) ...[
                      const SizedBox(height: 4),
                      Text(healthSpendLine(h)!,
                          key: const Key('health_spend_line'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: savingsLevel(h) == SavingsLevel.none ? FontWeight.w400 : FontWeight.w600,
                              color: savingsColor(savingsLevel(h)))), // D21
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
