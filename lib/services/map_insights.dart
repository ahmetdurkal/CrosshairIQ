import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/faceit_match.dart';
import '../models/faceit_player.dart';
import '../models/fight_analysis.dart';
import '../models/stats.dart';

/// Bir haritanın oyuncunun genel performansına göre durumu.
enum MapStrength {
  strong('Güçlü'),
  average('Ortalama'),
  weak('Zayıf'),
  unknown('Az veri');

  const MapStrength(this.label);
  final String label;
}

/// Tek haritanın birleşik performansı: FACEIT tüm zamanlar (segments),
/// son maçlar ve o haritada yüklenen videoların aim ölçümleri.
class MapPerformance {
  const MapPerformance({
    required this.map,
    required this.lifetime,
    required this.recent,
    required this.analyses,
    required this.fights,
    required this.aimSimulated,
    required this.strength,
    required this.baselineWinRate,
  });

  final String map;

  /// FACEIT tüm zamanlar; hesapta bu harita için segment yoksa null.
  final FaceitMapSegment? lifetime;

  /// Son maç listesinde bu haritada oynananlar (en yeni en başta).
  final List<FaceitMatch> recent;

  /// Bu haritaya ait analizler.
  final List<AnalysisResult> analyses;

  /// Aim metrikleri için kullanılan çatışmalar (gerçek ölçüm öncelikli).
  final List<FightAnalysis> fights;

  /// [fights] yalnızca simülasyon (demo) verisinden mi geliyor?
  final bool aimSimulated;
  final MapStrength strength;

  /// Karşılaştırma için genel kazanma oranı (0-100).
  final double? baselineWinRate;

  List<FaceitMatch> get _decided => recent.where((m) => m.won != null).toList();

  int get totalMatches => math.max(lifetime?.matches ?? 0, recent.length);

  /// Son maçlarda sonucu belli olanlar (true = galibiyet), en yeni en başta.
  List<bool> get recentForm => [for (final m in _decided) m.won!];

  double? get recentWinRate {
    final d = _decided;
    return d.isEmpty ? null : d.where((m) => m.won!).length / d.length * 100;
  }

  double? get recentKd => _avg(recent.map((m) => m.kd));
  double? get recentHs => _avg(recent.map((m) => m.hsPercent));

  /// Tüm zamanlar varsa o, yoksa son maçlar.
  double? get winRate => lifetime?.winRate ?? recentWinRate;
  double? get kd => lifetime?.kd ?? recentKd;
  double? get hs => lifetime?.avgHs ?? recentHs;

  /// Genel kazanma oranına göre fark (puan).
  double? get winRateDiff =>
      (winRate == null || baselineWinRate == null) ? null : winRate! - baselineWinRate!;

  /// Son maçların tüm zamanlara göre farkı (puan). Yeterli son maç yoksa null.
  double? get recentTrend {
    if (lifetime == null || _decided.length < MapInsights.minTrendMatches) return null;
    return recentWinRate! - lifetime!.winRate;
  }

  AimStats? get aim => fights.isEmpty ? null : AimStats.from(fights);

  static double? _avg(Iterable<double?> values) {
    final v = values.whereType<double>().toList();
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }
}

/// Tüm haritaların özeti.
class MapReport {
  const MapReport({
    required this.maps,
    required this.baselineWinRate,
    required this.baselineHs,
  });

  static const empty = MapReport(maps: [], baselineWinRate: null, baselineHs: null);

  /// En çok oynanan en başta.
  final List<MapPerformance> maps;
  final double? baselineWinRate;
  final double? baselineHs;

  bool get isEmpty => maps.isEmpty;

  List<MapPerformance> get _ranked =>
      maps.where((m) => m.strength != MapStrength.unknown && m.winRate != null).toList()
        ..sort((a, b) => b.winRate!.compareTo(a.winRate!));

  /// En yüksek kazanma oranlı, yeterli veriye sahip harita.
  MapPerformance? get best {
    final r = _ranked;
    return r.isEmpty || r.first.strength != MapStrength.strong ? null : r.first;
  }

  /// En düşük kazanma oranlı, yeterli veriye sahip ve "zayıf" harita.
  MapPerformance? get worst {
    final r = _ranked;
    return r.isEmpty || r.last.strength != MapStrength.weak ? null : r.last;
  }

  MapPerformance? byName(String map) => maps.where((m) => m.map == map).firstOrNull;
}

/// FACEIT verisini ve yüklenen analizleri harita bazında birleştirir.
class MapInsights {
  const MapInsights._();

  /// Bir haritanın güçlü/zayıf sayılması için gereken en az maç.
  static const minMatches = 5;

  /// Güçlü/zayıf eşiği: genel kazanma oranından fark (puan).
  static const strengthMargin = 5.0;

  /// Son form karşılaştırması için gereken en az son maç.
  static const minTrendMatches = 3;

  static MapReport build({
    FaceitLifetimeStats? lifetime,
    List<FaceitMatch> matches = const [],
    List<AnalysisResult> analyses = const [],
    List<FightAnalysis> fights = const [],
  }) {
    bool known(String map) => map.isNotEmpty && map != 'Bilinmiyor';

    final segments = {for (final s in lifetime?.maps ?? const <FaceitMapSegment>[]) s.map: s};
    final recentBy = <String, List<FaceitMatch>>{};
    for (final m in [...matches]..sort((a, b) => b.date.compareTo(a.date))) {
      if (known(m.map)) recentBy.putIfAbsent(m.map, () => []).add(m);
    }
    final analysesBy = <String, List<AnalysisResult>>{};
    for (final a in analyses) {
      if (known(a.mapName)) analysesBy.putIfAbsent(a.mapName, () => []).add(a);
    }

    // Genel kazanma oranı: FACEIT tüm zamanlar, yoksa son maçlar.
    double? baseline;
    double? baselineHs;
    if (lifetime != null && lifetime.matches > 0) {
      baseline = lifetime.winRate;
      baselineHs = lifetime.avgHs;
    } else {
      final decided = matches.where((m) => m.won != null).toList();
      if (decided.isNotEmpty) {
        baseline = decided.where((m) => m.won!).length / decided.length * 100;
      }
      final hs = matches.map((m) => m.hsPercent).whereType<double>().toList();
      if (hs.isNotEmpty) baselineHs = hs.reduce((a, b) => a + b) / hs.length;
    }

    final names = {...segments.keys, ...recentBy.keys, ...analysesBy.keys};
    final list = <MapPerformance>[];
    for (final map in names) {
      final mapAnalyses = analysesBy[map] ?? const <AnalysisResult>[];
      final real = {for (final a in mapAnalyses) if (!a.simulated && a.id != null) a.id!};
      final sim = {for (final a in mapAnalyses) if (a.simulated && a.id != null) a.id!};
      var aimFights = fights.where((f) => real.contains(f.analysisId)).toList();
      final aimSimulated = aimFights.isEmpty;
      if (aimSimulated) aimFights = fights.where((f) => sim.contains(f.analysisId)).toList();

      final seg = segments[map];
      final recent = recentBy[map] ?? const <FaceitMatch>[];
      list.add(MapPerformance(
        map: map,
        lifetime: seg,
        recent: recent,
        analyses: mapAnalyses,
        fights: aimFights,
        aimSimulated: aimSimulated && aimFights.isNotEmpty,
        strength: _strength(seg, recent, baseline),
        baselineWinRate: baseline,
      ));
    }

    list.sort((a, b) {
      final byMatches = b.totalMatches.compareTo(a.totalMatches);
      return byMatches != 0 ? byMatches : b.analyses.length.compareTo(a.analyses.length);
    });
    return MapReport(maps: list, baselineWinRate: baseline, baselineHs: baselineHs);
  }

  static MapStrength _strength(FaceitMapSegment? seg, List<FaceitMatch> recent, double? baseline) {
    final decided = recent.where((m) => m.won != null).toList();
    final matches = seg?.matches ?? decided.length;
    final winRate = seg?.winRate ??
        (decided.isEmpty ? null : decided.where((m) => m.won!).length / decided.length * 100);
    if (baseline == null || winRate == null || matches < minMatches) return MapStrength.unknown;
    final diff = winRate - baseline;
    if (diff >= strengthMargin) return MapStrength.strong;
    if (diff <= -strengthMargin) return MapStrength.weak;
    return MapStrength.average;
  }

  /// Harita için okunabilir tespitler (detay ekranı ve öneriler).
  static List<String> notes(MapPerformance p, {double? baselineHs}) {
    final notes = <String>[];
    final diff = p.winRateDiff;
    if (p.strength == MapStrength.unknown) {
      notes.add('Bu haritada henüz ${p.totalMatches} maçın var; güvenilir bir karşılaştırma '
          'için en az $minMatches maç gerekir.');
    } else if (diff != null) {
      final pts = diff.abs().round();
      notes.add(switch (p.strength) {
        MapStrength.strong => 'Kazanma oranın genel ortalamandan $pts puan yüksek; en iyi haritalarından biri.',
        MapStrength.weak => 'Kazanma oranın genel ortalamandan $pts puan düşük; bu haritada puan kaybediyorsun.',
        _ => 'Kazanma oranın genel ortalamanla aynı seviyede (fark $pts puan).',
      });
    }

    final kd = p.kd;
    if (kd != null) {
      if (kd < 0.95) {
        notes.add('K/D ${_fmt(kd)}: çatışmaların çoğunu kaybediyorsun. Açıları tek başına '
            'almak yerine takımla birlikte gir.');
      } else if (kd >= 1.15) {
        notes.add('K/D ${_fmt(kd)}: çatışmalarda güçlüsün.');
      }
    }

    final hs = p.hs;
    if (hs != null && baselineHs != null && (hs - baselineHs).abs() >= 4) {
      notes.add(hs < baselineHs
          ? 'HS oranın burada %${hs.round()} (genel %${baselineHs.round()}): nişan bu haritanın '
              'açılarında kafa hizasından kayıyor.'
          : 'HS oranın burada %${hs.round()} (genel %${baselineHs.round()}): nişan yerleşimin iyi.');
    }

    final trend = p.recentTrend;
    if (trend != null && trend.abs() >= 10) {
      final n = p.recentForm.length;
      notes.add(trend > 0
          ? 'Son $n maçta %${p.recentWinRate!.round()} kazandın: yükselişte.'
          : 'Son $n maçta yalnızca %${p.recentWinRate!.round()} kazandın: son dönemde düşüşte.');
    }

    final aim = p.aim;
    if (aim != null && aim.total > 0) {
      final src = p.aimSimulated ? ' (simülasyon verisi)' : '';
      if (aim.avgOffset > 80) {
        notes.add('Bu haritadaki videolarda nişanın ateş ettiğin noktadan ortalama '
            '${aim.avgOffset.round()} px uzaktaydı$src: açıları beklerken nişanı çıkış noktasına koy.');
      } else {
        notes.add('Bu haritadaki videolarda ortalama sapman ${aim.avgOffset.round()} px$src.');
      }
    }
    return notes;
  }

  static String _fmt(double v) => v.toStringAsFixed(2).replaceAll('.', ',');
}
