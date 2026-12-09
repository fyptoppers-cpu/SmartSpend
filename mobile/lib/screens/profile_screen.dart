import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/validators.dart';
import '../theme/app_theme.dart';

/// Financial profile (FR-03): monthly income, next salary date, emergency reserve.
/// Shown automatically after the first login; later opened from the dashboard avatar.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.firstTime = false});

  final bool firstTime;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _income = TextEditingController();
  final _reserve = TextEditingController();
  DateTime? _salaryDate;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _income.dispose();
    _reserve.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await context.read<Session>().api.get('/profile') as Map<String, dynamic>;
      if (!widget.firstTime || p['next_salary_date'] != null) {
        _income.text = p['monthly_income'].toString();
        _reserve.text = p['emergency_reserve'].toString();
        final d = p['next_salary_date'] as String?;
        _salaryDate = d == null ? null : DateTime.parse(d);
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: _today, // past dates are not allowed (D11); today is allowed
      lastDate: _today.add(const Duration(days: 366)),
      initialDate: (_salaryDate != null && !_salaryDate!.isBefore(_today)) ? _salaryDate! : _today,
      helpText: 'Next salary date',
    );
    if (picked != null) setState(() => _salaryDate = picked);
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (_salaryDate == null) {
      setState(() => _error = 'Pick your next salary date');
      return;
    }
    setState(() => _busy = true);
    final session = context.read<Session>();
    try {
      await session.api.put('/profile', {
        'monthly_income': normalizeAmount(_income.text),
        'emergency_reserve': normalizeAmount(_reserve.text),
        'next_salary_date': isoDate(_salaryDate!),
      });
      await session.refreshUser(); // profile_complete → true, root switches to the app
      if (mounted && !widget.firstTime) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (e) {
      setState(() => _error = e.field('next_salary_date') ?? e.field('monthly_income') ??
          e.field('emergency_reserve') ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(widget.firstTime ? 'Set up your wallet' : 'Profile'),
        automaticallyImplyLeading: !widget.firstTime,
        actions: [
          TextButton.icon(
            onPressed: () async {
              await session.logout();
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            },
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    if (widget.firstTime)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 20),
                        child: Text(
                            'SmartSpend uses these to work out what you can safely spend before payday.',
                            style: TextStyle(color: AppColors.muted, fontSize: 15)),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(_error!, style: const TextStyle(color: AppColors.red)),
                      ),
                    TextFormField(
                      controller: _income,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Monthly income', prefixText: 'Rs '),
                      validator: (v) => validateAmount(v, allowZero: true, max: '999999999999'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _reserve,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                          labelText: 'Emergency reserve',
                          prefixText: 'Rs ',
                          helperText: 'Money SmartSpend never counts as spendable'),
                      validator: (v) => validateAmount(v, allowZero: true, max: '999999999999'),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event, color: AppColors.primary),
                      title: const Text('Next salary date'),
                      subtitle: Text(_salaryDate == null ? 'Not set' : isoDate(_salaryDate!)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _pickDate,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: _busy ? null : _save,
                        child: _busy
                            ? const SizedBox(
                                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                            : Text(widget.firstTime ? 'Continue' : 'Save'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
