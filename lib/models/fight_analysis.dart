import 'dart:math' as math;

/// Atış anındaki sonuç.
enum ShotResult {
  hit('İsabet'),
  miss('Iska'),

  /// Videodan analizde: seriden sonra kill feed'de kill görülmedi. Iska
  /// olduğu kesin değildir (isabet edip öldürememiş olabilir).
  noKill('Kill yok');

  const ShotResult(this.label);
  final String label;

  static ShotResult fromName(String? name) => ShotResult.values.firstWhere(
        (e) => e.name == name,
        orElse: () => ShotResult.miss,
      );
}

/// Tek bir çatışmanın (düello) 4 adımlı aim analizi.
///
/// Adımlar:
///  1. Başlangıç Nişanı  -> [preAimNote], [preAimOffsetX], [preAimOffsetY], [preAimImage]
///  2. Hedefe Giriş Süresi -> [timingNote], [timeToTargetMs], [timingImage]
///  3. Düzeltme          -> [correctionNote], [correctionPx], [correctionImage]
///  4. Atış Anı          -> [shotNote], [shotResult], [shotImage]
///
/// Görseller mobilde tam yol değil, uygulama klasöründeki **dosya adı** olarak
/// saklanır (iOS'ta klasör yolu güncellemelerde değişebilir). Web'de dosya
/// sistemi olmadığı için görselin kendisi `data:` URI olarak saklanır
/// (bkz. `ImageStorage`).
class FightAnalysis {
  const FightAnalysis({
    this.id,
    required this.analysisId,
    required this.round,
    required this.description,
    this.mainImage,
    this.preAimNote = '',
    this.preAimOffsetX = 0,
    this.preAimOffsetY = 0,
    this.preAimImage,
    this.timingNote = '',
    this.timeToTargetMs = 0,
    this.timingImage,
    this.correctionNote = '',
    this.correctionPx = 0,
    this.correctionImage,
    this.shotNote = '',
    required this.shotResult,
    this.shotImage,
    this.videoTimeMs,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  /// Bağlı olduğu demo/video analizi (`analyses` tablosu).
  final int analysisId;
  final int round;
  final String description;

  /// Üstteki büyük görsel.
  final String? mainImage;

  // 1. Başlangıç nişanı
  final String preAimNote;

  /// Yatay sapma (px). + sağ, - sol.
  final double preAimOffsetX;

  /// Dikey sapma (px). + yukarı, - aşağı.
  final double preAimOffsetY;
  final String? preAimImage;

  // 2. Hedefe giriş süresi
  final String timingNote;
  final int timeToTargetMs;
  final String? timingImage;

  // 3. Düzeltme
  final String correctionNote;

  /// Hedefe vardıktan sonra yapılan düzeltmenin büyüklüğü (px).
  final double correctionPx;
  final String? correctionImage;

  // 4. Atış anı
  final String shotNote;
  final ShotResult shotResult;
  final String? shotImage;

  /// Videodan çıkarılan çatışmalarda, çatışmanın videodaki başlangıç anı (ms).
  /// Demo ve elle girilen çatışmalarda null.
  final int? videoTimeMs;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Nişangahın hedefe olan toplam (öklid) uzaklığı.
  double get offsetDistance =>
      math.sqrt(preAimOffsetX * preAimOffsetX + preAimOffsetY * preAimOffsetY);

  bool get isHit => shotResult == ShotResult.hit;

  /// Videodan çıkarılan çatışmalarda raund bilinmez; [round] çatışma sırasıdır.
  bool get isVideoEngagement => videoTimeMs != null;

  /// "Raund 7" / videoda "Çatışma 3".
  String get title => isVideoEngagement ? 'Çatışma $round' : 'Raund $round';

  /// Kısa etiket: "R7" / "Ç3".
  String get shortTag => isVideoEngagement ? 'Ç$round' : 'R$round';

  /// Liste küçük resmi için ilk bulunan görsel.
  String? get thumbnail =>
      mainImage ?? preAimImage ?? timingImage ?? correctionImage ?? shotImage;

  /// Bu analize ait tüm görsel dosya adları (silme işlemlerinde kullanılır).
  List<String> get allImages => [
        mainImage,
        preAimImage,
        timingImage,
        correctionImage,
        shotImage,
      ].whereType<String>().toList();

  /// Görsel içeren veritabanı kolonları.
  static const imageColumns = [
    'main_image',
    'pre_aim_image',
    'timing_image',
    'correction_image',
    'shot_image',
  ];

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'analysis_id': analysisId,
        'round': round,
        'description': description,
        'main_image': mainImage,
        'pre_aim_note': preAimNote,
        'pre_aim_offset_x': preAimOffsetX,
        'pre_aim_offset_y': preAimOffsetY,
        'pre_aim_image': preAimImage,
        'timing_note': timingNote,
        'time_to_target_ms': timeToTargetMs,
        'timing_image': timingImage,
        'correction_note': correctionNote,
        'correction_px': correctionPx,
        'correction_image': correctionImage,
        'shot_note': shotNote,
        'shot_result': shotResult.name,
        'shot_image': shotImage,
        'video_time_ms': videoTimeMs,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory FightAnalysis.fromMap(Map<String, Object?> m) => FightAnalysis(
        id: m['id'] as int?,
        analysisId: m['analysis_id'] as int,
        round: m['round'] as int,
        description: m['description'] as String,
        mainImage: m['main_image'] as String?,
        preAimNote: (m['pre_aim_note'] as String?) ?? '',
        preAimOffsetX: (m['pre_aim_offset_x'] as num?)?.toDouble() ?? 0,
        preAimOffsetY: (m['pre_aim_offset_y'] as num?)?.toDouble() ?? 0,
        preAimImage: m['pre_aim_image'] as String?,
        timingNote: (m['timing_note'] as String?) ?? '',
        timeToTargetMs: (m['time_to_target_ms'] as int?) ?? 0,
        timingImage: m['timing_image'] as String?,
        correctionNote: (m['correction_note'] as String?) ?? '',
        correctionPx: (m['correction_px'] as num?)?.toDouble() ?? 0,
        correctionImage: m['correction_image'] as String?,
        shotNote: (m['shot_note'] as String?) ?? '',
        shotResult: ShotResult.fromName(m['shot_result'] as String?),
        shotImage: m['shot_image'] as String?,
        videoTimeMs: m['video_time_ms'] as int?,
        createdAt: DateTime.parse(m['created_at'] as String),
        updatedAt: DateTime.parse(m['updated_at'] as String),
      );

  /// Görsellerin saklanma biçimi (bkz. `ImageStorage`): mobilde dosya adı,
  /// web'de `data:image/jpeg;base64,...` metni.
  FightAnalysis copyWith({
    int? id,
    int? analysisId,
    String? mainImage,
    String? preAimImage,
    String? timingImage,
    String? correctionImage,
    String? shotImage,
    int? videoTimeMs,
  }) =>
      FightAnalysis.fromMap({
        ...toMap(),
        'id': id ?? this.id,
        'analysis_id': analysisId ?? this.analysisId,
        'main_image': mainImage ?? this.mainImage,
        'pre_aim_image': preAimImage ?? this.preAimImage,
        'timing_image': timingImage ?? this.timingImage,
        'correction_image': correctionImage ?? this.correctionImage,
        'shot_image': shotImage ?? this.shotImage,
        'video_time_ms': videoTimeMs ?? this.videoTimeMs,
      });
}
