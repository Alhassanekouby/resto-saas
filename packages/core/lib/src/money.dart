/// Formatage des montants. Les montants sont stockés en entiers dans
/// l'unité de la devise (GNF et XOF n'ont pas de décimales).
String formatMoney(int amount, String currency) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('\u202F'); // espace fine insécable
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}$buffer $currency';
}

/// Lit un montant saisi (« 45 000 », « 45000 ») ; null si invalide.
int? parseMoney(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\u202F\u00A0.]'), '');
  if (cleaned.isEmpty) return null;
  final value = int.tryParse(cleaned);
  return (value == null || value < 0) ? null : value;
}
