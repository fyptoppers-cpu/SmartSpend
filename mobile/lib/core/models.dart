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

/// One Health Score component from GET /health-score explanation.components (FR-22).
/// Values stay as the API's decimal strings ("0.8571", "30.00"); nothing is recomputed here.
class HealthComponent {
  HealthComponent.fromJson(this.key, Map<String, dynamic> j)
      : value = j['value'].toString(),
        weight = j['weight'].toString(),
        weightedPoints = j['weighted_points'].toString(),
        raw = j;

  final String key; // budget | savings | trend | anomaly
  final String value;
  final String weight;
  final String weightedPoints;
  final Map<String, dynamic> raw;

  /// Maximum points for this component: weight × 100. The API sends weights with 2 dp
  /// ("0.35", "0.20"), so dropping the point gives the whole number: "0.35" → "35".
  String get maxPoints => int.parse(weight.replaceAll('.', '')).toString();
}

/// GET /health-score (Step 6.1). Score/band come from the server (D20 h): the app never
/// re-applies the 70/40 thresholds.
class HealthScore {
  HealthScore.fromJson(Map<String, dynamic> j)
      : score = j['score'].toString(),
        band = j['band'] as String,
        b = j['b'].toString(),
        s = j['s'].toString(),
        t = j['t'].toString(),
        a = j['a'].toString(),
        messages = List<String>.from((j['explanation'] as Map)['messages'] as List),
        weakest = (j['explanation'] as Map)['weakest'] as String?,
        month = (j['explanation'] as Map)['month'] as String?,
        components = {
          for (final e in (((j['explanation'] as Map)['components'] as Map?) ?? const {}).entries)
            e.key as String: HealthComponent.fromJson(e.key as String, Map<String, dynamic>.from(e.value as Map)),
        },
        computedAt = DateTime.parse(j['computed_at'] as String);

  final String score; // "93.33"
  final String band; // GREEN | YELLOW | RED
  final String b, s, t, a;
  final List<String> messages;
  final String? weakest;
  final String? month; // "2026-12-01"
  final Map<String, HealthComponent> components;
  final DateTime computedAt;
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

/// "0.6000" → "60%", "0.125" → "12.5%" (display only).
String formatFractionPct(String fraction) {
  final p = (double.tryParse(fraction) ?? 0) * 100;
  final s = p.toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}%';
}

/// Live line for the dashboard card, built from the savings component the server returned,
/// e.g. "Saving 60% of income this month · Rs 40,000.00 spent". Changes with every expense even
/// while the score itself stays the same (S is capped once savings reach the 20% target).
String? healthSpendLine(HealthScore h) {
  final s = h.components['savings']?.raw;
  if (s == null) return null;
  final spent = formatMoney(s['month_spend'].toString());
  if (s['income'].toString() == '0.00') return '$spent spent this month · set your income to score savings';
  return 'Saving ${formatFractionPct(s['savings_rate'].toString())} of income this month · $spent spent';
}

/// D21 (user, 2026-12-11): warning level for the SAVINGS part only (display rule; the overall
/// score and its 70/40 bands are unchanged). Savings rate below 10% → low, 10% to under 20% →
/// medium, 20%+ → good. No monthly income → none (can't be scored).
enum SavingsLevel { none, low, medium, good }

/// "0.0500" → 500 (ten-thousandths), so the 10% / 20% boundaries compare exactly.
int _tenThousandths(String fraction) {
  final p = fraction.trim().split('.');
  final frac = '${p.length > 1 ? p[1] : ''}0000'.substring(0, 4);
  return int.parse(p[0]) * 10000 + int.parse(frac);
}

SavingsLevel savingsLevel(HealthScore h) {
  final s = h.components['savings']?.raw;
  if (s == null || s['income'].toString() == '0.00') return SavingsLevel.none;
  final rate = _tenThousandths(s['savings_rate'].toString());
  if (rate < 1000) return SavingsLevel.low; // below 10%
  if (rate < 2000) return SavingsLevel.medium; // 10% to under 20%
  return SavingsLevel.good; // 20% target or more
}
