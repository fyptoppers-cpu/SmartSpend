import 'dart:math';

class AppUser {
  AppUser({required this.id, required this.fullName, required this.email, required this.role,
      required this.profileComplete});

  final String id;
  final String fullName;
  final String email;
  final String role;
  final bool profileComplete;

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['user_id'] as String,
        fullName: j['full_name'] as String,
        email: j['email'] as String,
        role: j['role'] as String,
        profileComplete: j['profile_complete'] as bool? ?? false,
      );
}

class CategoryInfo {
  CategoryInfo(this.id, this.name);
  final int id;
  final String name;

  factory CategoryInfo.fromJson(Map<String, dynamic> j) =>
      CategoryInfo(j['category_id'] as int, j['name'] as String);
}

class TxItem {
  TxItem.fromJson(Map<String, dynamic> j)
      : id = j['transaction_id'] as String,
        type = j['tx_type'] as String,
        merchant = j['merchant'] as String,
        amount = j['amount'].toString(),
        date = DateTime.parse(j['tx_date'] as String),
        category = j['category'] == null ? null : CategoryInfo.fromJson(j['category'] as Map<String, dynamic>),
        source = j['category_source'] as String?,
        confidence = (j['ai_confidence'] as num?)?.toDouble(),
        needsConfirmation = j['needs_confirmation'] as bool? ?? false,
        isAnomaly = j['is_anomaly'] as bool? ?? false;

  final String id;
  final String type; // INCOME | EXPENSE
  final String merchant;
  final String amount; // decimal string from the API, e.g. "1450.00" (never parsed to double for maths)
  final DateTime date;
  final CategoryInfo? category;
  final String? source; // USER | AI | AI_FALLBACK
  final double? confidence;
  final bool needsConfirmation;
  final bool isAnomaly;

  bool get isIncome => type == 'INCOME';
}

class WalletSummary {
  WalletSummary.fromJson(Map<String, dynamic> j)
      : balance = j['current_balance'].toString(),
        monthIncome = j['month_income'].toString(),
        monthExpense = j['month_expense'].toString(),
        daysToSalary = j['days_to_salary'] as int?,
        safeToSpend = j['safe_to_spend']?.toString();

  final String balance;
  final String monthIncome;
  final String monthExpense;
  final int? daysToSalary;
  final String? safeToSpend;
}

/// Random UUID v4 used as client_ref: one per form, so a double tap or a retry can never
/// create the same transaction twice (backend answers 409).
String newClientRef() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// "48250.00" → "Rs 48,250.00"
String formatMoney(String amount, {bool withSign = false, bool negative = false}) {
  final parts = amount.split('.');
  final whole = parts[0].replaceAll('-', '');
  final out = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) out.write(',');
    out.write(whole[i]);
  }
  final cents = parts.length > 1 ? '.${parts[1].padRight(2, '0')}' : '';
  final sign = withSign ? (negative ? '−' : '+') : '';
  return '${sign}Rs $out$cents';
}

/// Body of the "Delete this transaction?" dialog (Step 2.3). The server does the maths;
/// this only explains what will happen to the balance.
String deleteConfirmText(TxItem tx) {
  final money = formatMoney(tx.amount);
  return tx.isIncome
      ? '$money will be taken out of your balance. '
          "If your balance is lower than that, the delete will be refused."
      : '$money will be added back to your balance.';
}

/// Snackbar after a successful delete, from the DELETE /transactions/{id} response.
String deletedText(Map<String, dynamic> res) {
  final what = res['tx_type'] == 'INCOME' ? 'Income' : 'Expense';
  return '$what deleted. Balance: ${formatMoney(res['current_balance'].toString())}';
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// GET /health-score (D24): the share of this month's income not yet spent, 0-100.
/// Score and band come from the server: the app never re-applies the 70/30 thresholds.
/// Money and percentages stay as the API's decimal strings.
class HealthScore {
  HealthScore.fromJson(Map<String, dynamic> j)
      : score = j['score'].toString(),
        band = j['band'] as String,
        month = j['month'] as String,
        monthIncome = j['month_income'].toString(),
        monthExpense = j['month_expense'].toString(),
        left = j['left'].toString(),
        spentPct = j['spent_pct']?.toString(),
        messages = List<String>.from(j['messages'] as List),
        computedAt = DateTime.parse(j['computed_at'] as String);

  final String score; // "19.00"
  final String band; // GREEN | YELLOW (shown as "Amber") | RED
  final String month; // "2026-12-01"
  final String monthIncome; // "100000.00"
  final String monthExpense; // "81000.00"
  final String left; // "19000.00", negative when overspent
  final String? spentPct; // "81.00"; null when no income this month
  final List<String> messages;
  final DateTime computedAt;

  bool get hasIncome => spentPct != null;
}

/// GET /health-score/history item (newest first from the server).
class HealthHistoryItem {
  HealthHistoryItem.fromJson(Map<String, dynamic> j)
      : id = j['hs_id'] as String,
        score = j['score'].toString(),
        band = j['band'] as String,
        computedAt = DateTime.parse(j['computed_at'] as String);

  final String id;
  final String score;
  final String band;
  final DateTime computedAt;
}

/// "87.50" → 8750 (hundredths), so score changes are exact integer maths, never floating point.
int _hundredths(String score) {
  final p = score.trim().split('.');
  final frac = '${p.length > 1 ? p[1] : ''}00'.substring(0, 2);
  return int.parse(p[0]) * 100 + int.parse(frac);
}

/// Message shown after a transaction changes data, e.g. "Health Score: 87.50 (−12.50)"
/// or "Health Score: 100.00 (no change)".
String healthChangeText(String oldScore, String newScore) {
  final d = _hundredths(newScore) - _hundredths(oldScore);
  if (d == 0) return 'Health Score: $newScore (no change)';
  final a = d.abs();
  return 'Health Score: $newScore (${d > 0 ? '+' : '−'}${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')})';
}

/// "81.00" → "81%", "12.50" → "12.5%", "120.00" → "120%" (string only, no floating point).
String formatPct(String twoDp) {
  var t = twoDp;
  if (t.contains('.')) {
    t = t.replaceFirst(RegExp(r'0+$'), '');
    if (t.endsWith('.')) t = t.substring(0, t.length - 1);
  }
  return '$t%';
}

/// The line the user asked for (D24), e.g. "Spent 81% of income (Rs 81,000.00 of Rs 100,000.00)".
String healthSpentLine(HealthScore h) {
  final spent = formatMoney(h.monthExpense);
  if (!h.hasIncome) return 'No income recorded this month · $spent spent';
  return 'Spent ${formatPct(h.spentPct!)} of income ($spent of ${formatMoney(h.monthIncome)})';
}
