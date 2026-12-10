/// Form doğrulama yardımcıları. Hepsi `TextFormField.validator` imzasına uyar
/// (hata yoksa `null`, varsa Türkçe hata mesajı döner).
abstract final class Validators {
  static final _usernameRegex = RegExp(r'^[A-Za-z0-9_.\-]{3,20}$');

  /// Hem "12.5" hem "12,5" girişini kabul eder.
  static double? parseDouble(String? value) =>
      double.tryParse((value ?? '').trim().replaceAll(',', '.'));

  static int? parseInt(String? value) => int.tryParse((value ?? '').trim());

  static String? required(String? value, {String field = 'Bu alan'}) =>
      (value == null || value.trim().isEmpty) ? '$field zorunludur' : null;

  static String? username(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Kullanıcı adı zorunludur';
    if (!_usernameRegex.hasMatch(v)) {
      return '3-20 karakter; harf, rakam, _ . - kullanılabilir';
    }
    return null;
  }

  static String? textLength(
    String? value, {
    required String field,
    int min = 0,
    int max = 500,
  }) {
    final v = value?.trim() ?? '';
    if (min > 0 && v.isEmpty) return '$field zorunludur';
    if (v.length < min) return '$field en az $min karakter olmalı';
    if (v.length > max) return '$field en fazla $max karakter olabilir';
    return null;
  }

  static String? intInRange(
    String? value, {
    required int min,
    required int max,
    String field = 'Değer',
  }) {
    if (value == null || value.trim().isEmpty) return '$field zorunlu';
    final n = parseInt(value);
    if (n == null) return 'Tam sayı girin';
    if (n < min || n > max) return '$min–$max arası olmalı';
    return null;
  }

  static String? doubleInRange(
    String? value, {
    required double min,
    required double max,
    String field = 'Değer',
  }) {
    if (value == null || value.trim().isEmpty) return '$field zorunlu';
    final n = parseDouble(value);
    if (n == null) return 'Geçerli bir sayı girin';
    if (n < min || n > max) {
      return '${_fmt(min)}–${_fmt(max)} arası olmalı';
    }
    return null;
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}
