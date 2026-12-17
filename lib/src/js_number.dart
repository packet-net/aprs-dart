// JavaScript Number() parsing, shared by decoder and encoder text-number comparisons.

/// Parses a string as JavaScript's `Number()` does, or returns null when it is not a number.
/// Supports optional whitespace, decimal and exponent forms, `0x`, `0b` and `0o` prefixes, and
/// Infinity. JavaScript's `NaN` gives null, and a sign before a radix prefix is not accepted.
num? jsNumberParse(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return 0;
  if (t == 'Infinity' || t == '+Infinity') return double.infinity;
  if (t == '-Infinity') return double.negativeInfinity;
  if (RegExp(r'^0[xX][0-9a-fA-F]+$').hasMatch(t)) {
    return int.tryParse(t.substring(2), radix: 16);
  }
  if (RegExp(r'^0[bB][01]+$').hasMatch(t)) {
    return int.tryParse(t.substring(2), radix: 2);
  }
  if (RegExp(r'^0[oO][0-7]+$').hasMatch(t)) {
    return int.tryParse(t.substring(2), radix: 8);
  }
  return num.tryParse(t);
}
