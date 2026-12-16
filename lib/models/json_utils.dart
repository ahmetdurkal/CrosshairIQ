/// FACEIT API'si sayıları çoğu yerde metin olarak döndürür ("1.12", "48").
/// Bu yardımcılar hem sayı hem metin girişini güvenle çevirir; beklenmeyen
/// bir değer gelirse uygulama çökmek yerine `null` döner.
double? parseDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim().replaceAll(',', '.'));
  return null;
}

int? parseInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v.trim()) ?? double.tryParse(v.trim())?.round();
  return null;
}

/// Boş metni `null` kabul eder.
String? nonEmpty(Object? v) => (v is String && v.trim().isNotEmpty) ? v.trim() : null;

/// Map içinde güvenli erişim: `asMap(json['games'])?['cs2']`.
Map<String, dynamic>? asMap(Object? v) =>
    v is Map ? v.map((k, val) => MapEntry(k.toString(), val)) : null;

List<dynamic> asList(Object? v) => v is List ? v : const [];

/// FACEIT zaman damgaları saniye (history) veya milisaniye (stats) olabilir.
DateTime? parseTimestamp(Object? v) {
  final n = parseInt(v);
  if (n != null && n > 0) {
    // 10^11'den büyükse milisaniyedir.
    return n > 100000000000
        ? DateTime.fromMillisecondsSinceEpoch(n)
        : DateTime.fromMillisecondsSinceEpoch(n * 1000);
  }
  if (v is String) return DateTime.tryParse(v);
  return null;
}

/// "de_dust2" -> "Dust II", "de_mirage" -> "Mirage".
String normalizeMapName(String? raw) {
  final v = nonEmpty(raw);
  if (v == null) return 'Bilinmiyor';
  final key = v.toLowerCase().replaceFirst(RegExp(r'^(de|cs|ar)_'), '');
  const known = {
    'dust2': 'Dust II',
    'mirage': 'Mirage',
    'inferno': 'Inferno',
    'nuke': 'Nuke',
    'ancient': 'Ancient',
    'anubis': 'Anubis',
    'vertigo': 'Vertigo',
    'overpass': 'Overpass',
    'train': 'Train',
    'cache': 'Cache',
    'office': 'Office',
    'italy': 'Italy',
  };
  return known[key] ?? (key.isEmpty ? v : key[0].toUpperCase() + key.substring(1));
}
