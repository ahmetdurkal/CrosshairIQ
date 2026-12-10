import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/fight_analysis.dart';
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
/// ŞU AN SİMÜLASYONDUR: Gerçek bir .dem ayrıştırıcı veya görüntü işleme
/// backend'i henüz yok. Dosya yükleme akışı, ilerleme adımları ve sonuç
/// formatı gerçek motorla birebir aynı olacak şekilde tasarlandı; ileride
/// sadece [analyze] metodunun içi bir API çağrısıyla değiştirilecek.
///
/// Sonuçlar dosya adı + boyutundan türetilen sabit bir tohumla (seed)
/// üretilir: aynı dosya her seferinde aynı raporu verir.
///
/// GERÇEK OLAN KISIM: Video yüklendiğinde her çatışma için videodan 4 kare
/// (başlangıç nişanı, hedefe giriş, düzeltme, atış anı) gerçekten çıkarılır
/// ve raporda bu karelerle anlatılır. Kareler videonun zaman çizelgesine
/// yayılır; çatışma anlarının tespiti ise simülasyondur.
class DemoAnalyzer {
  const DemoAnalyzer({
    this.stepDuration = const Duration(milliseconds: 850),
    this.openFrames = openFrameSession,
  });

  /// Her ilerleme adımının süresi (testlerde kısaltılır).
  final Duration stepDuration;

  /// Videoyu kare çıkarmak için açan fonksiyon (testlerde sahtesi verilir).
  final Future<FrameSession?> Function(UploadedFile file) openFrames;

  /// Kare çıkarma adımının indeksi (bkz. [stepsFor]).
  static const _frameStep = 1;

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
          'Video okunuyor',
          'Kareler çıkarılıyor',
          'Nişangah ve hedef tespit ediliyor',
          'Nişan metrikleri hesaplanıyor',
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
    var draft = _simulate(file, source, mapHint: mapHint, faceitMatchId: faceitMatchId);

    final steps = stepsFor(source);
    for (var i = 0; i < steps.length; i++) {
      void report(String label, [double within = 0]) => onProgress?.call(AnalysisProgress(
            step: i,
            totalSteps: steps.length,
            label: label,
            within: within,
          ));
      report(steps[i]);
      if (source == AnalysisSource.video && i == _frameStep) {
        draft = await _attachFrames(file, draft, (done, total) {
          report('${steps[i]} ($done/$total)', done / total);
        });
      } else {
        await Future<void>.delayed(stepDuration);
      }
    }
    onProgress?.call(
      AnalysisProgress(step: steps.length, totalSteps: steps.length, label: 'Tamamlandı'),
    );
    return draft;
  }

  /// Her çatışmaya videodan 4 kare ekler. Video açılamazsa (ör. tarayıcının
  /// oynatamadığı bir codec) taslak karesiz döner; rapor yine oluşur.
  Future<AnalysisDraft> _attachFrames(
    UploadedFile file,
    AnalysisDraft draft,
    void Function(int done, int total) onFrame,
  ) async {
    FrameSession? session;
    try {
      session = await openFrames(file);
    } catch (_) {
      session = null;
    }
    if (session == null) return draft;

    try {
      final duration = session.durationMs;
      final duels = draft.duels;
      final n = duels.length;
      final total = n * 4;
      final rng = math.Random(_stableSeed('frames|${file.name}|${file.sizeBytes}'));
      final last = math.max(0, duration - 120);
      var done = 0;
      final out = <FightAnalysis>[];

      for (var i = 0; i < n; i++) {
        final d = duels[i];
        // Çatışmalar videoya eşit aralıklarla yayılır, dilim içinde biraz kayar.
        final slot = duration / n;
        final start = (slot * i + slot * (0.25 + rng.nextDouble() * 0.4)).round();
        // 4 an: başlangıç -> hedefe varış -> düzeltme sonu -> atış.
        final entry = start + d.timeToTargetMs;
        final times = [start, entry, entry + 140, entry + 280].map((t) => t.clamp(0, last)).toList();

        final refs = <String?>[];
        for (final t in times) {
          refs.add(await session.capture(t));
          onFrame(++done, total);
        }
        out.add(d.copyWith(
          videoTimeMs: times.first,
          preAimImage: refs[0],
          timingImage: refs[1],
          correctionImage: refs[2],
          shotImage: refs[3],
        ));
      }
      return AnalysisDraft(result: draft.result, duels: out);
    } finally {
      await session.close();
    }
  }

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
