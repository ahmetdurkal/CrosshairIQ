import 'fight_analysis.dart';
import 'training_item.dart';
import 'workshop_map.dart';

/// Bir grup çatışmanın (bir analiz ya da tüm analizler) özet metrikleri.
class AimStats {
  const AimStats({
    required this.total,
    required this.hits,
    required this.avgOffset,
    required this.avgTimeMs,
    required this.avgCorrectionPx,
    required this.cleanFlicks,
  });

  final int total;
  final int hits;

  /// Ortalama başlangıç sapması (px).
  final double avgOffset;

  /// Ortalama hedefe giriş süresi (ms).
  final double avgTimeMs;

  /// Ortalama düzeltme miktarı (px).
  final double avgCorrectionPx;

  /// Düzeltme gerektirmeyen (< 8 px) çatışma sayısı.
  final int cleanFlicks;

  /// 0-100
  double get hitRate => total == 0 ? 0 : hits / total * 100;

  factory AimStats.from(List<FightAnalysis> fights) {
    if (fights.isEmpty) {
      return const AimStats(
        total: 0,
        hits: 0,
        avgOffset: 0,
        avgTimeMs: 0,
        avgCorrectionPx: 0,
        cleanFlicks: 0,
      );
    }
    final n = fights.length;
    return AimStats(
      total: n,
      hits: fights.where((f) => f.isHit).length,
      avgOffset: fights.fold<double>(0, (s, f) => s + f.offsetDistance) / n,
      avgTimeMs: fights.fold<double>(0, (s, f) => s + f.timeToTargetMs) / n,
      avgCorrectionPx: fights.fold<double>(0, (s, f) => s + f.correctionPx) / n,
      cleanFlicks: fights.where((f) => f.correctionPx < 8).length,
    );
  }
}

/// Verilerden türetilen egzersiz önerisi (Çalışma Planı ekranı).
class Recommendation {
  const Recommendation({
    required this.title,
    required this.reason,
    required this.exercise,
    required this.category,
    this.maps = const [],
    this.evidence,
    this.needsData = false,
  });

  final String title;
  final String reason;
  final String exercise;
  final TrainingCategory category;

  /// Bu öneri için Steam Atölyesi haritaları (ilki birincil).
  final List<WorkshopMap> maps;

  /// Önerinin dayandığı veri, ör. "3 analiz · 12 çatışma".
  final String? evidence;

  /// Henüz analiz yok: arayüz video yükleme kısayolu gösterir.
  final bool needsData;
}
