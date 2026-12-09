import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/validators.dart';
import '../theme/app_theme.dart';
import 'category_sheet.dart';

/// Add income (FR-04) or expense (FR-05). An expense with "Let AI decide" is categorized by the
/// backend (FR-19); if the AI is unsure the user is asked to confirm (D4).
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key, required this.income});

  final bool income;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _form = GlobalKey<FormState>();
  final _merchant = TextEditingController();
  final _amount = TextEditingController();
  final String _clientRef = newClientRef(); // same ref for retries of THIS form → no duplicates
  DateTime _date = DateTime.now();
  List<CategoryInfo> _categories = [];
  int? _categoryId; // null = Let AI decide
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.income) _loadCategories();
  }

  @override
  void dispose() {
    _merchant.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final list = await context.read<Session>().api.get('/categories') as List;
      setState(() => _categories =
          list.map((e) => CategoryInfo.fromJson(e as Map<String, dynamic>)).toList());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day), // no future dates
      initialDate: _date,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final api = context.read<Session>().api;
    try {
      final body = <String, dynamic>{
        'merchant': _merchant.text.trim(),
        'amount': normalizeAmount(_amount.text),
        'tx_date': isoDate(_date),
        'client_ref': _clientRef,
      };
      if (!widget.income && _categoryId != null) body['category_id'] = _categoryId;
      final res = await api.post(widget.income ? '/transactions/income' : '/transactions/expense', body);
      final tx = TxItem.fromJson(res as Map<String, dynamic>);
      if (!mounted) return;
      if (tx.needsConfirmation) {
        await _askToConfirm(tx);
      } else if (tx.source == 'AI') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Saved · AI: ${tx.category?.name} (${((tx.confidence ?? 0) * 100).round()}%)')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (e.code == 'DUPLICATE_SUBMISSION') {
        if (mounted) Navigator.of(context).pop(true); // already saved by an earlier tap
        return;
      }
      setState(() => _error = e.field('amount') ?? e.field('merchant') ?? e.field('tx_date') ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _askToConfirm(TxItem tx) async {
    final pick = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Which category is this?'),
        content: Text('We weren\'t sure about "${tx.merchant}", so it was saved as Other.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Other')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Choose category')),
        ],
      ),
    );
    if (!mounted) return;
    final api = context.read<Session>().api;
    final chosen = pick == true
        ? await showCategorySheet(context, _categories, tx.category?.id, tx.merchant)
        : tx.category?.id; // "Keep Other" also confirms, so the question disappears
    if (chosen == null) return;
    try {
      await api.patch('/transactions/${tx.id}/category', {'category_id': chosen});
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.income ? 'Add income' : 'Add expense';
    return Scaffold(
      appBar: AppBar(backgroundColor: AppColors.bg, title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(_error!, style: const TextStyle(color: AppColors.red)),
                ),
              TextFormField(
                controller: _merchant,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: widget.income ? 'Source (e.g. Monthly salary)' : 'Merchant (e.g. KFC Gulberg)',
                  counterText: '',
                ),
                validator: validateMerchant,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount', prefixText: 'Rs '),
                validator: validateAmount,
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event, color: AppColors.primary),
                title: const Text('Date'),
                subtitle: Text(isoDate(_date)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickDate,
              ),
              if (!widget.income) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('✨ Let AI decide')),
                    for (final c in _categories) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ],
              const SizedBox(height: 28),
              SizedBox(
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: _busy ? null : _submit, // disabled while saving: blocks double taps
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : Text(title),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
