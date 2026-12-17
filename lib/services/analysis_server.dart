import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'demo_analyzer.dart';
import 'media/frame_session.dart';

/// Video analiz sunucusunun (bkz. `server/`) adresi. Derlerken
/// `--dart-define=ANALYSIS_SERVER_URL=http://...` ile değiştirilir.
const analysisServerUrl = String.fromEnvironment(
  'ANALYSIS_SERVER_URL',
  defaultValue: 'http://127.0.0.1:8787',
);

/// Sunucuya ulaşılamadı ya da sunucu hata döndü.
class AnalysisServerException implements Exception {
  const AnalysisServerException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Sunucunun bulduğu tek bir çatışma (oyuncunun kendi atış serisi).
///
/// Uzaklıklar 1920x1080 referans ekranda pikseldir; ekranın ortasında
/// 1° ≈ 12,6 px.
class VideoEngagement {
  const VideoEngagement({
    required this.index,
    required this.shotMs,
    required this.lastShotMs,
    required this.shots,
    required this.startMs,
    required this.entryMs,
    required this.correctionMs,
    required this.flick,
    required this.offsetX,
    required this.offsetY,
    required this.timeToTargetMs,
    required this.correctionPx,
    required this.overflick,
    required this.onTargetHoldMs,
    required this.movingAtShot,
    required this.kill,
    required this.reliable,
  });

  final int index;
  final int shotMs;
  final int lastShotMs;
  final int shots;

  /// Flick'in başladığı, hedefe varıldığı ve düzeltmenin görüldüğü anlar.
  final int startMs;
  final int entryMs;
  final int correctionMs;

  /// false: nişan atıştan önce zaten hedefteydi (pre-aim).
  final bool flick;

  /// Başlangıçta nişanın, atış anındaki konuma göre yeri. + sağ / + yukarı.
  final double offsetX;
  final double offsetY;
  final int timeToTargetMs;
  final double correctionPx;
  final bool overflick;

  /// Hedefe vardıktan sonra ateş etmeden geçen süre.
  final int onTargetHoldMs;
  final bool movingAtShot;
  final bool kill;

  /// false: yakın bir duvar arkasından yürürken nişan dönüşü, yürümeden
  /// güvenle ayrılamadı; değerler yanıltıcı olabilir.
  final bool reliable;

  factory VideoEngagement.fromJson(Map<String, dynamic> j) {
    int i(String k) => (j[k] as num?)?.round() ?? 0;
    double d(String k) => (j[k] as num?)?.toDouble() ?? 0;
    bool b(String k, [bool fallback = false]) => (j[k] as bool?) ?? fallback;
    return VideoEngagement(
      index: i('index'),
      shotMs: i('shot_ms'),
      lastShotMs: i('last_shot_ms'),
      shots: i('shots'),
      startMs: i('start_ms'),
      entryMs: i('entry_ms'),
      correctionMs: i('correction_ms'),
      flick: b('flick'),
      offsetX: d('offset_x'),
      offsetY: d('offset_y'),
      timeToTargetMs: i('time_to_target_ms'),
      correctionPx: d('correction_px'),
      overflick: b('overflick'),
      onTargetHoldMs: i('on_target_hold_ms'),
      movingAtShot: b('moving_at_shot'),
      kill: b('kill'),
      reliable: b('reliable', true),
    );
  }
}

class VideoAnalysisResponse {
  const VideoAnalysisResponse({
    required this.durationMs,
    required this.hasAudio,
    required this.engagements,
    required this.warnings,
  });

  final int durationMs;
  final bool hasAudio;
  final List<VideoEngagement> engagements;
  final List<String> warnings;

  factory VideoAnalysisResponse.fromJson(Map<String, dynamic> j) => VideoAnalysisResponse(
        durationMs: (j['duration_ms'] as num?)?.round() ?? 0,
        hasAudio: (j['has_audio'] as bool?) ?? false,
        engagements: [
          for (final e in (j['engagements'] as List? ?? const []))
            if (e is Map<String, dynamic>) VideoEngagement.fromJson(e),
        ],
        warnings: [for (final w in (j['warnings'] as List? ?? const [])) '$w'],
      );
}

/// Videoyu sunucuya yükleyip analiz sonucunu döndürür. [onUpload]: yükleme
/// ilerlemesi (0..1), sunucu analiz ederken 1'de kalır.
typedef VideoAnalysisEngine = Future<VideoAnalysisResponse> Function(
  UploadedFile file, {
  void Function(double fraction)? onUpload,
});

Future<VideoAnalysisResponse> analyzeVideoOnServer(
  UploadedFile file, {
  void Function(double fraction)? onUpload,
}) async {
  final base = Uri.parse(analysisServerUrl);
  // Önce sunucunun ayakta olduğundan emin ol: aynı portu başka bir uygulama
  // kullanıyorsa ya da sunucu kapalıysa yükleme sonsuza kadar beklemesin.
  try {
    final health = await http.get(base.resolve('/health')).timeout(const Duration(seconds: 5));
    if (health.statusCode != 200 || !health.body.contains('"ok"')) throw StateError('health');
  } catch (_) {
    throw AnalysisServerException(
      'Analiz sunucusuna ulaşılamadı ($analysisServerUrl). Sunucunun çalıştığından '
      've bu portu başka bir uygulamanın kullanmadığından emin ol.',
    );
  }

  final uri = base.resolve('/analyze');
  final UploadResponse res;
  try {
    res = await uploadForAnalysis(file, uri, onProgress: onUpload);
  } catch (e) {
    throw AnalysisServerException(
      'Analiz sunucusuna ulaşılamadı ($analysisServerUrl). Sunucunun çalıştığından emin ol.',
    );
  }
  if (res.statusCode != 200) {
    String detail = 'HTTP ${res.statusCode}';
    try {
      final body = jsonDecode(res.body);
      if (body is Map && body['detail'] is String) detail = body['detail'] as String;
    } catch (_) {}
    throw AnalysisServerException('Sunucu videoyu analiz edemedi: $detail', statusCode: res.statusCode);
  }
  final body = jsonDecode(res.body);
  if (body is! Map<String, dynamic>) {
    throw const AnalysisServerException('Sunucudan beklenmeyen yanıt geldi.');
  }
  return VideoAnalysisResponse.fromJson(body);
}
