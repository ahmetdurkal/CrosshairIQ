import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/fight_analysis.dart';
import 'analysis_server.dart';
import 'media/frame_session.dart';

/// Analiz edilecek dosyanın platformdan bağımsız özeti.
class UploadedFile {
  const UploadedFile({required this.name, required this.sizeBytes, this.handle});
  final String name;
  final int sizeBytes;

  /// Platformun dosya nesnesi (mobilde `PlatformFile`, web'de tarayıcının
  /// `File` nesnesi). Videodan kare çıkarmak için kullanılır; testlerde null.
  final Object? handle;

  String get extension {
    final i = name.lastIndexOf('.');
    return i < 0 ? '' : name.substring(i + 1).toLowerCase();
  }
}

/// Demo / video analiz motoru.
///
/// **Video**: Gerçek analiz. Video `server/` altındaki analiz sunucusuna
/// yüklenir; sunucu oyuncunun kendi atışlarını sesten (ve namlu
/// parlamasından), nişan hareketini görüntü kaymasından, kill'leri kill
/// feed'den bulur. Her çatışma için videodan 4 kare, sunucunun bulduğu gerçek
/// anlardan (flick başlangıcı, hedefe varış, düzeltme, atış) alınır.
///
/// **Demo (.dem)**: ŞU AN SİMÜLASYONDUR. Sonuçlar dosya adı + boyutundan
/// türetilen sabit bir tohumla üretilir ve "Simülasyon" olarak işaretlenir.
class DemoAnalyzer {
  const DemoAnalyzer({
    this.stepDuration = const Duration(milliseconds: 850),
    this.openFrames = openFrameSession,
    this.videoEngine = analyzeVideoOnServer,
  });

  /// Demo simülasyonundaki her ilerleme adımının süresi (testlerde kısaltılır).
  final Duration stepDuration;

  /// Videoyu kare çıkarmak için açan fonksiyon (testlerde sahtesi verilir).
  final Future<FrameSession?> Function(UploadedFile file) openFrames;

  /// Videoyu analiz eden fonksiyon (varsayılan: analiz sunucusu).
  final VideoAnalysisEngine videoEngine;

  static const demoExtensions = ['dem'];
  static const videoExtensions = ['mp4', 'mov', 'mkv', 'webm', 'avi'];

  /// Desteklenmeyen uzantıda null döner.
  static AnalysisSource? sourceFor(UploadedFile file) {
    if (demoExtensions.contains(file.extension)) return AnalysisSource.demo;
    if (videoExtensions.contains(file.extension)) return AnalysisSource.video;
    return null;
  }

  static List<String> stepsFor(AnalysisSource source) => source == AnalysisSource.demo
      ? const [
          'Dosya okunuyor',
          'Demo ayrıştırılıyor (tick verisi)',
          'Çatışmalar tespit ediliyor',
          'Nişan metrikleri hesaplanıyor',
          'Rapor hazırlanıyor',
        ]
      : const [
          'Video sunucuya yükleniyor',
          'Atışlar ve nişan hareketi analiz ediliyor',
          'Çatışma anlarından kareler alınıyor',
          'Rapor hazırlanıyor',
        ];

  Future<AnalysisDraft> analyze(
    UploadedFile file, {
    String? mapHint,
    String? faceitMatchId,
    void Function(AnalysisProgress progress)? onProgress,
  }) async {
    final source = sourceFor(file);
    if (source == null) {
      throw ArgumentError('Desteklenmeyen dosya türü: .${file.extension}');
    }
    if (source == AnalysisSource.video) {
      return _analyzeVideo(file, mapHint: mapHint, faceitMatchId: faceitMatchId, onProgress: onProgress);
    }

    final draft = _simulate(file, source, mapHint: mapHint, faceitMatchId: faceitMatchId);
    final steps = stepsFor(source);
    for (var i = 0; i < steps.length; i++) {
      onProgress?.call(AnalysisProgress(step: i, totalSteps: steps.length, label: steps[i]));
      await Future<void>.delayed(stepDuration);
    }
    onProgress?.call(
      AnalysisProgress(step: steps.length, totalSteps: steps.length, label: 'Tamamlandı'),
    );
    return draft;
  }

  // ---------------------------------------------------------------- Video --

  Future<AnalysisDraft> _analyzeVideo(
    UploadedFile file, {
    String? mapHint,
    String? faceitMatchId,
    void Function(AnalysisProgress progress)? onProgress,
  }) async {
    final steps = stepsFor(AnalysisSource.video);
    void report(int step, String label, [double within = 0]) => onProgress?.call(
          AnalysisProgress(step: step, totalSteps: steps.length, label: label, within: within),
        );

    report(0, steps[0]);
    var analyzing = false;
    final res = await videoEngine(file, onUpload: (f) {
      if (f < 1) {
        report(0, '${steps[0]} (%${(f * 100).floor()})', f);
      } else if (!analyzing) {
        analyzing = true;
        report(1, steps[1]);
      }
    });
    if (!analyzing) report(1, steps[1]);

    if (res.engagements.isEmpty) {
      throw AnalysisServerException(
        res.warnings.isNotEmpty
            ? res.warnings.join(' ')
            : 'Videoda analiz edilebilir atış bulunamadı.',
      );
    }

    final now = DateTime.now();
    var duels = [for (final e in res.engagements) _duelFrom(e, now)];

    report(2, steps[2]);
    duels = await _attachFrames(file, duels, res.engagements, (done, total) {
      report(2, '${steps[2]} ($done/$total)', done / total);
    });

    report(3, steps[3]);
    onProgress?.call(AnalysisProgress(step: steps.length, totalSteps: steps.length, label: 'Tamamlandı'));

    // Skor, ölçümü güvenilir çatışmalardan hesaplanır (hiç yoksa hepsinden).
    final reliable = [
      for (var i = 0; i < duels.length; i++)
        if (res.engagements[i].reliable) duels[i],
    ];
    return AnalysisDraft(
      result: AnalysisResult(
        fileName: file.name,
        source: AnalysisSource.video,
        fileSizeBytes: file.sizeBytes,
        mapName: mapHint ?? _guessMap(file.name),
        faceitMatchId: faceitMatchId,
        overallScore: _score(reliable.isEmpty ? duels : reliable),
        simulated: false,
        createdAt: now,
      ),
      duels: duels,
    );
  }

  /// Her çatışmaya videodan, sunucunun bulduğu gerçek anlardan 4 kare ekler.
  /// Video tarayıcıda/cihazda açılamazsa (ör. desteklenmeyen codec) rapor
  /// karesiz oluşur.
  Future<List<FightAnalysis>> _attachFrames(
    UploadedFile file,
    List<FightAnalysis> duels,
    List<VideoEngagement> engagements,
    void Function(int done, int total) onFrame,
  ) async {
    FrameSession? session;
    try {
      session = await openFrames(file);
    } catch (_) {
      session = null;
    }
    if (session == null) return duels;

    try {
      final last = math.max(0, session.durationMs - 60);
      final total = duels.length * 4;
      var done = 0;
      final out = <FightAnalysis>[];
      for (var i = 0; i < duels.length; i++) {
        final refs = <String?>[];
        for (final t in frameTimes(engagements[i])) {
          refs.add(await session.capture(t.clamp(0, last)));
          onFrame(++done, total);
        }
        out.add(duels[i].copyWith(
          preAimImage: refs[0],
          timingImage: refs[1],
          correctionImage: refs[2],
          shotImage: refs[3],
        ));
      }
      return out;
    } finally {
      await session.close();
    }
  }

  /// Bir çatışmanın 4 adımı için videodaki anlar (ms): başlangıç nişanı,
  /// hedefe varış, düzeltme, atış. Flick yoksa (pre-aim) atıştan önceki
  /// bekleyiş gösterilir.
  static List<int> frameTimes(VideoEngagement e) => e.flick
      ? [e.startMs, e.entryMs, e.correctionMs, e.shotMs + 40]
      : [e.shotMs - 450, e.shotMs - 200, e.shotMs - 60, e.shotMs + 40];

  static FightAnalysis _duelFrom(VideoEngagement e, DateTime now) {
    final dist = math.sqrt(e.offsetX * e.offsetX + e.offsetY * e.offsetY);
    final warn = e.reliable
        ? ''
        : ' ⚠ Bu çatışmada yakın bir duvarın arkasından hareket ettiğin için nişan '
            'dönüşü yürümeden tam ayrılamadı; değerler yanıltıcı olabilir.';
    return FightAnalysis(
      analysisId: 0,
      round: e.index,
      description: [
        '▶ ${_clock(e.shotMs)}',
        '${e.shots} mermi',
        if (e.kill) 'Kill',
        if (!e.reliable) 'düşük güven',
      ].join(' · '),
      preAimOffsetX: e.offsetX,
      preAimOffsetY: e.offsetY,
      preAimNote: '${_videoPreAimNote(e, dist)}$warn',
      timeToTargetMs: e.timeToTargetMs,
      timingNote: _videoTimingNote(e),
      correctionPx: e.correctionPx,
      correctionNote: _videoCorrectionNote(e),
      shotResult: e.kill ? ShotResult.hit : ShotResult.noKill,
      shotNote: _videoShotNote(e),
      videoTimeMs: e.flick ? e.startMs : math.max(0, e.shotMs - 450),
      createdAt: now,
      updatedAt: now,
    );
  }

  static String _clock(int ms) {
    final s = ms ~/ 1000;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// Referans px -> ekran ortasında yaklaşık derece (16:9, 1080p'de 720 px odak).
  static String _deg(double px) => '${(math.atan(px / 720) * 180 / math.pi).toStringAsFixed(1)}°';

  static String _videoPreAimNote(VideoEngagement e, double dist) {
    if (!e.flick || dist < 12) {
      return 'Nişan, ateş ettiğin noktada hazırdı (pre-aim); flick gerekmedi.';
    }
    final parts = <String>[];
    if (e.offsetX.abs() >= 12) {
      parts.add('${e.offsetX.abs().round()} px ${e.offsetX < 0 ? 'solunda' : 'sağında'}');
    }
    if (e.offsetY.abs() >= 12) {
      parts.add('${e.offsetY.abs().round()} px ${e.offsetY < 0 ? 'altında' : 'üstünde'}');
    }
    final where = parts.isEmpty ? '${dist.round()} px uzağında' : parts.join(' ve ');
    final advice = dist > 150
        ? ' Açıyı tutarken nişanı rakibin çıkacağı noktaya daha yakın konumla.'
        : dist > 50
            ? ' Fena değil; ön nişanı biraz daha hassas tutabilirsin.'
            : ' İyi ön nişan; sadece küçük bir ayar gerekti.';
    return 'Başlangıçta nişan, ateş ettiğin noktanın $where (≈${_deg(dist)}).$advice';
  }

  static String _videoTimingNote(VideoEngagement e) {
    if (!e.flick) {
      return e.onTargetHoldMs > 0
          ? 'Hareket gerekmedi; nişan atıştan ${e.onTargetHoldMs} ms önce hedefteydi.'
          : 'Hareket gerekmedi; nişan hedefteydi.';
    }
    final ms = e.timeToTargetMs;
    final base = ms <= 200
        ? 'Hızlı flick: hedefe $ms ms\'de vardın.'
        : ms <= 350
            ? 'Hedefe $ms ms\'de vardın; kabul edilebilir ama daha hızlı olabilir.'
            : 'Hedefe varman $ms ms sürdü; nişanı uzaktan taşımak zorunda kaldın.';
    final hold = e.onTargetHoldMs > 400
        ? ' Hedefe vardıktan sonra ateş etmek için ${e.onTargetHoldMs} ms bekledin.'
        : '';
    return '$base$hold';
  }

  static String _videoCorrectionNote(VideoEngagement e) {
    if (!e.flick) return 'Düzeltme gerekmedi.';
    final px = e.correctionPx;
    if (px < 8) return 'Düzeltme gerekmedi; temiz flick.';
    return e.overflick
        ? 'Hedefi ${px.round()} px (≈${_deg(px)}) geçtin (overflick) ve geri çektin.'
        : 'Flick ${px.round()} px (≈${_deg(px)}) kısa kaldı; ek bir düzeltme yaptın.';
  }

  static String _videoShotNote(VideoEngagement e) {
    final result = e.kill
        ? 'Seri kill ile bitti (${e.shots} mermi).'
        : 'Bu seriden sonra kill tespit edilmedi (${e.shots} mermi).';
    final moving = e.movingAtShot ? ' Atış anında nişan hâlâ hareket ediyordu; önce dur, sonra ateş et.' : '';
    return '$result$moving';
  }

  /// Genel skor: sapma, hız ve kill oranının ağırlıklı ortalaması.
  static int _score(List<FightAnalysis> duels) {
    final n = duels.length;
    if (n == 0) return 0;
    final avgDist = duels.fold<double>(0, (s, d) => s + d.offsetDistance) / n;
    final avgMs = duels.fold<double>(0, (s, d) => s + d.timeToTargetMs) / n;
    final hitRate = duels.where((d) => d.isHit).length / n;
    return (0.35 * (100 - avgDist / 3).clamp(0, 100) +
            0.30 * (100 - (avgMs - 150) / 4).clamp(0, 100) +
            0.35 * hitRate * 100)
        .round()
        .clamp(0, 100);
  }

  // ------------------------------------------------------- Demo simülasyonu --

  AnalysisDraft _simulate(
    UploadedFile file,
    AnalysisSource source, {
    String? mapHint,
    String? faceitMatchId,
  }) {
    final rng = math.Random(_stableSeed('${file.name}|${file.sizeBytes}'));
    final now = DateTime.now();
    final map = mapHint ?? _guessMap(file.name);

    final count = 6 + rng.nextInt(5);
    final rounds = <int>{};
    while (rounds.length < count) {
      rounds.add(1 + rng.nextInt(24));
    }

    final duels = <FightAnalysis>[];
    for (final round in (rounds.toList()..sort())) {
      // Oyuncuların en sık hatası: nişanın hedefin biraz altında olması.
      final dx = _gauss(rng) * 35;
      final dy = _gauss(rng) * 22 - 12;
      final dist = math.sqrt(dx * dx + dy * dy);
      final ms = (170 + rng.nextInt(330) + dist * 1.5).round();
      final correction = math.max(0.0, dist * 0.4 + _gauss(rng) * 10);
      final overflick = rng.nextBool();
      final hitChance = (0.9 - dist / 180 - (ms - 200) / 900).clamp(0.12, 0.92);
      final hit = rng.nextDouble() < hitChance;
      final moving = !hit && rng.nextDouble() < 0.45;

      duels.add(FightAnalysis(
        analysisId: 0,
        round: round,
        description: '${_pick(rng, _spots)} · ${_pick(rng, _weapons)} · ${_pick(rng, _situations)}',
        preAimOffsetX: _round1(dx),
        preAimOffsetY: _round1(dy),
        preAimNote: _preAimNote(dx, dy, dist),
        timeToTargetMs: ms,
        timingNote: _timingNote(ms),
        correctionPx: _round1(correction),
        correctionNote: _correctionNote(correction, overflick),
        shotResult: hit ? ShotResult.hit : ShotResult.miss,
        shotNote: _shotNote(hit, moving, ms),
        createdAt: now,
        updatedAt: now,
      ));
    }

    // Genel skor: sapma, hız ve isabetin ağırlıklı ortalaması.
    final n = duels.length;
    final avgDist = duels.fold<double>(0, (s, d) => s + d.offsetDistance) / n;
    final avgMs = duels.fold<double>(0, (s, d) => s + d.timeToTargetMs) / n;
    final hitRate = duels.where((d) => d.isHit).length / n;
    final score = (0.35 * (100 - avgDist).clamp(0, 100) +
            0.30 * (100 - (avgMs - 150) / 4).clamp(0, 100) +
            0.35 * hitRate * 100)
        .round();

    return AnalysisDraft(
      result: AnalysisResult(
        fileName: file.name,
        source: source,
        fileSizeBytes: file.sizeBytes,
        mapName: map,
        faceitMatchId: faceitMatchId,
        overallScore: score.clamp(0, 100),
        simulated: true,
        createdAt: now,
      ),
      duels: duels,
    );
  }

  // ---- Metin üretimi: metriklere göre madde madde açıklama ----

  static String _preAimNote(double dx, double dy, double dist) {
    if (dist <= 15) return 'Nişan hedefin üzerinde hazırdı; ön nişan (pre-aim) başarılı.';
    final parts = <String>[];
    if (dy < -12) parts.add('nişan kafa hizasının ${dy.abs().round()} px altında kaldı');
    if (dy > 12) parts.add('nişan kafa hizasının ${dy.round()} px üstündeydi');
    if (dx.abs() > 15) {
      parts.add('yatayda ${dx.abs().round()} px ${dx > 0 ? 'sağa' : 'sola'} kaymıştı');
    }
    if (parts.isEmpty) parts.add('nişan hedefe ${dist.round()} px uzaktaydı');
    final advice = dy < -12
        ? 'Köşe açarken nişanı kafa hizasında tut.'
        : 'Açıyı köşeye daha yakın tutarak ön nişan al.';
    return '${parts.join(', ')}. $advice'.replaceFirstMapped(
      RegExp(r'^.'),
      (m) => m[0]!.toUpperCase(),
    );
  }

  static String _timingNote(int ms) {
    if (ms <= 250) return 'Hızlı tepki ($ms ms). Hedefe giriş süresi ideal aralıkta.';
    if (ms <= 400) return '$ms ms: kabul edilebilir ama rakip önce ateş edebilir. Hedef 250 ms altı.';
    return '$ms ms ile geç kaldın. Büyük ihtimalle nişanı uzaktan taşımak zorunda kaldın.';
  }

  static String _correctionNote(double px, bool overflick) {
    if (px < 8) return 'Düzeltme gerekmedi; temiz flick.';
    return overflick
        ? 'Hedefi ${px.round()} px geçtin (overflick) ve geri çekmek zorunda kaldın.'
        : 'Flick ${px.round()} px kısa kaldı; ikinci bir mikro düzeltme yaptın.';
  }

  static String _shotNote(bool hit, bool moving, int ms) {
    if (hit) {
      return ms <= 300
          ? 'İlk mermi isabet etti; düelloyu sen başlattın.'
          : 'İsabet etti, ancak geç ateş ettiğin için risk aldın.';
    }
    return moving
        ? 'Iska: atış anında hâlâ hareket ediyordun (counter-strafe eksik).'
        : 'Iska: düzeltme bitmeden ateş ettin, ilk mermi hedefin yanından geçti.';
  }

  // ---- Yardımcılar ----

  static const _spots = ['A Site', 'B Site', 'Orta', 'A Uzun', 'B Tünel', 'Kısa', 'Merdiven', 'Pencere'];
  static const _weapons = ['AK-47', 'M4A1-S', 'M4A4', 'AWP', 'Desert Eagle', 'USP-S', 'Glock-18'];
  static const _situations = ['1v1', 'Giriş (entry)', 'Retake', 'Savunma', 'Trade', 'Clutch'];

  static T _pick<T>(math.Random r, List<T> list) => list[r.nextInt(list.length)];

  /// Yaklaşık normal dağılım (Box-Muller).
  static double _gauss(math.Random r) {
    final u1 = math.max(r.nextDouble(), 1e-9);
    final u2 = r.nextDouble();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }

  /// Platformdan bağımsız sabit tohum (FNV-1a). `String.hashCode` her
  /// platformda aynı olmak zorunda değil, bu yüzden kendi hash'imizi kullanıyoruz.
  static int _stableSeed(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0x7fffffff;
    }
    return h;
  }

  static double _round1(double v) => (v * 10).roundToDouble() / 10;

  static String _guessMap(String fileName) {
    final lower = fileName.toLowerCase();
    const maps = {
      'mirage': 'Mirage', 'inferno': 'Inferno', 'dust': 'Dust II', 'nuke': 'Nuke',
      'ancient': 'Ancient', 'anubis': 'Anubis', 'vertigo': 'Vertigo',
      'overpass': 'Overpass', 'train': 'Train',
    };
    for (final e in maps.entries) {
      if (lower.contains(e.key)) return e.value;
    }
    return 'Bilinmiyor';
  }
}
