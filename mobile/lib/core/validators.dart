import 'dart:convert';

/// Client-side checks mirror the backend rules (PLAN.md D7, D10) so users get instant feedback.
/// The backend still validates everything; these only improve the experience.

String? validateName(String? v) {
  final s = (v ?? '').trim();
  if (s.length < 2) return 'Enter your full name';
  if (s.length > 100) return 'At most 100 characters';
  if (_digit.hasMatch(s)) return 'Name cannot contain numbers';
  return null;
}

/// D25: any decimal digit in any script (0-9, Urdu ۰-۹, Arabic ٠-٩), same as the backend.
final _digit = RegExp(r'\p{Nd}', unicode: true);

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? validateEmail(String? v) {
  final s = (v ?? '').trim();
  if (s.isEmpty) return 'Enter your email';
  if (s.length > 254 || !_email.hasMatch(s)) return 'Enter a valid email';
  return null;
}

String? validateNewPassword(String? v) {
  final s = v ?? '';
  final bytes = utf8.encode(s).length;
  if (bytes < 8) return 'At least 8 characters';
  if (bytes > 72) return 'Too long (max 72 bytes)';
  if (!RegExp(r'[A-Za-zÀ-￿]').hasMatch(s.replaceAll(RegExp(r'[0-9]'), ''))) {
    return 'Add at least one letter';
  }
  if (!RegExp(r'[0-9]').hasMatch(s)) return 'Add at least one digit';
  return null;
}

String? validateRequired(String? v, String label) =>
    (v ?? '').isEmpty ? 'Enter your $label' : null;

final _money = RegExp(r'^\d{1,12}(\.\d{1,2})?$');

/// Positive money with max 2 decimals and ≤ 10,000,000 (D10). [allowZero] for profile fields.
String? validateAmount(String? v, {bool allowZero = false, String max = '10000000'}) {
  final s = (v ?? '').trim().replaceAll(',', '');
  if (s.isEmpty) return 'Enter an amount';
  if (!_money.hasMatch(s)) return 'Numbers only, up to 2 decimals';
  final value = double.parse(s); // only for range checks; the string is what gets sent
  if (!allowZero && value <= 0) return 'Must be more than 0';
  if (value > double.parse(max)) return 'Too large (max Rs 10,000,000)';
  return null;
}

String normalizeAmount(String v) => v.trim().replaceAll(',', '');

String? validateMerchant(String? v) {
  final s = (v ?? '').trim();
  if (s.isEmpty) return 'Enter a name';
  if (s.length > 100) return 'At most 100 characters';
  return null;
}
