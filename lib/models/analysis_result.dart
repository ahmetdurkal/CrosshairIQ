import 'fight_analysis.dart';

/// Yüklenen dosyanın türü.
enum AnalysisSource {
  demo('Demo (.dem)'),
  video('Video kaydı');

  const AnalysisSource(this.label);
  final String label;

  static AnalysisSource fromName(String? n) =>
      AnalysisSource.values.firstWhere((e) => e.name == n, orElse: () => AnalysisSource.demo);
}

/// Bir demo/video yüklemesinin analiz raporu. Rapordaki tek tek çatışmalar
/// (düellolar) `fight_analyses` tablosunda bu kaydın id'si ile tutulur.
class AnalysisResult {
  const AnalysisResult({
    this.id,
    required this.fileName,
    required this.source,
    required this.fileSizeBytes,
    required this.mapName,
    this.faceitMatchId,
    required this.overallScore,
    required this.simulated,
    required this.createdAt,
  });

  final int? id;
  final String fileName;
  final AnalysisSource source;
  final int fileSizeBytes;
  final String mapName;

  /// Kullanıcı yüklerken bir FACEIT maçı seçtiyse onun id'si.
  final String? faceitMatchId;

  /// 0-100 genel aim skoru.
  final int overallScore;

  /// Sonuç simülasyonla mı üretildi? (Gerçek demo ayrıştırıcı bağlanana kadar true.)
  final bool simulated;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'file_name': fileName,
        'source': source.name,
        'file_size': fileSizeBytes,
        'map_name': mapName,
        'faceit_match_id': faceitMatchId,
        'overall_score': overallScore,
        'simulated': simulated ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory AnalysisResult.fromMap(Map<String, Object?> m) => AnalysisResult(
        id: m['id'] as int?,
        fileName: m['file_name'] as String,
        source: AnalysisSource.fromName(m['source'] as String?),
        fileSizeBytes: (m['file_size'] as int?) ?? 0,
        mapName: (m['map_name'] as String?) ?? 'Bilinmiyor',
        faceitMatchId: m['faceit_match_id'] as String?,
        overallScore: (m['overall_score'] as int?) ?? 0,
        simulated: (m['simulated'] as int?) == 1,
        createdAt: DateTime.parse(m['created_at'] as String),
      );

  AnalysisResult copyWith({int? id}) => AnalysisResult.fromMap({...toMap(), 'id': id ?? this.id});
}

/// Analiz motorunun ürettiği, henüz veritabanına yazılmamış sonuç.
class AnalysisDraft {
  const AnalysisDraft({required this.result, required this.duels});
  final AnalysisResult result;

  /// analysisId alanları kayıt sırasında doldurulur.
  final List<FightAnalysis> duels;
}

/// Analiz sırasında ekranda gösterilen ilerleme.
class AnalysisProgress {
  const AnalysisProgress({
    required this.step,
    required this.totalSteps,
    required this.label,
    this.within = 0,
  });
  final int step;
  final int totalSteps;
  final String label;

  /// Uzun süren adımlarda (kare çıkarma) adımın içindeki ilerleme, 0..1.
  final double within;

  double get fraction =>
      totalSteps == 0 ? 0 : ((step + within.clamp(0, 1)) / totalSteps).clamp(0, 1);
}
