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

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
