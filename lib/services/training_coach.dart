import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/fight_analysis.dart';
import '../models/stats.dart';
import '../models/training_item.dart';
import '../models/workshop_map.dart';
import 'map_insights.dart';

/// Yüklenen analizlerden kişisel antrenman önerileri üretir.
///
/// Gerçek ölçüm (video) analizleri varsa yalnızca onlar kullanılır;
/// simülasyon (demo) verisi ancak başka veri yoksa ve "simülasyon verisi"
/// etiketiyle kullanılır. Uzaklıklar 1080p referans px'tir (1° ≈ 12,6 px).
class TrainingCoach {
  const TrainingCoach._();

  /// Nişanın ateş edilen noktaya ortalama uzaklığı bunun üstündeyse (≈6°)
  /// nişan yerleşimi önerilir.
  static const offsetLimitPx = 80.0;

  /// Flick'lerde hedefe varış süresi bunun üstündeyse tepki önerilir.
  static const flickTimeLimitMs = 250.0;

  /// "Büyük düzeltme" sayılan miktar ve tetikleyen oran.
  static const bigCorrectionPx = 20.0;
  static const bigCorrectionShare = 0.4;

  /// Kill / isabet oranı bunun altındaysa atış disiplini önerilir (%).
  static const killRateLimit = 50.0;

  static List<Recommendation> recommend({
    required List<FightAnalysis> fights,
    required List<AnalysisResult> analyses,
    List<TrainingItem> items = const [],
    MapReport? maps,
  }) {
    final realIds = {for (final a in analyses) if (!a.simulated && a.id != null) a.id!};
    final real = fights.where((f) => realIds.contains(f.analysisId)).toList();
    final simulated = real.isEmpty;
    final data = simulated ? fights : real;

    final recs = <Recommendation>[];
    if (data.isEmpty) {
      recs.add(Recommendation(
        title: 'Başlangıç rutini',
        reason: 'Henüz analiz yok. Kendi bakış açından sesli bir oyun videosu yükle; '
            'öneriler gerçek nişan hatalarına göre kişiselleşsin. O zamana kadar '
            'bu kısa rutinle ısın.',
        exercise: _exercise(WorkshopMap.aimBotz),
        category: TrainingCategory.reaction,
        maps: const [WorkshopMap.aimBotz, WorkshopMap.recoilMaster, WorkshopMap.yprac],
        needsData: true,
      ));
    } else {
      recs.addAll(_fromFights(data, _evidence(data, simulated)));
    }

    // FACEIT'e göre genel ortalamanın belirgin altında kalınan harita.
    final weak = maps?.worst;
    if (weak != null) recs.add(_weakMap(weak));

    // 3+ kez tekrarlanan ve henüz çözülmemiş hatalar için özel öneri.
    for (final item in items) {
      if (!item.isCompleted && item.occurrences >= 3) {
        final maps = WorkshopMap.forCategory(item.category);
        recs.add(Recommendation(
          title: 'Tekrarlayan hata: ${item.title}',
          reason: 'Bu hatayı ${item.occurrences} kez kaydettin.',
          exercise: maps.isEmpty ? item.category.suggestions[1] : _exercise(maps.first),
          category: item.category,
          maps: maps.take(2).toList(),
        ));
      }
    }
    return recs;
  }

  static List<Recommendation> _fromFights(List<FightAnalysis> fights, String evidence) {
    final n = fights.length;
    final flicks = fights.where((f) => f.offsetDistance >= 12).toList();
    final avgOffset = fights.fold<double>(0, (s, f) => s + f.offsetDistance) / n;
    final avgFlickMs = flicks.isEmpty
        ? 0.0
        : flicks.fold<double>(0, (s, f) => s + f.timeToTargetMs) / flicks.length;
    final big = fights.where((f) => f.correctionPx >= bigCorrectionPx).toList();
    final avgBig = big.isEmpty ? 0.0 : big.fold<double>(0, (s, f) => s + f.correctionPx) / big.length;
    final killRate = fights.where((f) => f.isHit).length / n * 100;
    final isVideo = fights.any((f) => f.isVideoEngagement);

    // (öncelik, öneri): sorunun hedeften ne kadar uzak olduğuna göre sıralanır.
    final scored = <(double, Recommendation)>[];

    if (avgOffset > offsetLimitPx) {
      scored.add((
        avgOffset / offsetLimitPx,
        Recommendation(
          title: 'Nişan yerleşimini iyileştir',
          reason: '$n çatışmanın ${flicks.length}\'inde nişanı hedefe taşımak zorunda kaldın. '
              'Nişanın, ateş ettiğin noktadan ortalama ${avgOffset.round()} px '
              '(≈${_deg(avgOffset)}) uzaktaydı. Hedef: 40 px altı. Açıları tutarken '
              'nişanı rakibin çıkacağı noktada, kafa hizasında beklet.',
          exercise: _exercise(WorkshopMap.yprac),
          category: TrainingCategory.crosshairPlacement,
          maps: const [WorkshopMap.yprac, WorkshopMap.aimHub5e],
          evidence: evidence,
        ),
      ));
    }

    if (flicks.length >= 2 && avgFlickMs > flickTimeLimitMs) {
      scored.add((
        avgFlickMs / flickTimeLimitMs,
        Recommendation(
          title: 'Flick hızını artır',
          reason: '${flicks.length} flick\'te hedefe ortalama ${avgFlickMs.round()} ms\'de vardın. '
              'Hedef: 200 ms altı. Hızlı ama tek hareketle hedefe git.',
          exercise: _exercise(WorkshopMap.fastAim),
          category: TrainingCategory.reaction,
          maps: const [WorkshopMap.fastAim, WorkshopMap.aimBotz],
          evidence: evidence,
        ),
      ));
    }

    if (n >= 2 && big.length / n >= bigCorrectionShare) {
      scored.add((
        big.length / n / bigCorrectionShare,
        Recommendation(
          title: 'Düzeltmeleri azalt',
          reason: 'Çatışmaların %${(big.length / n * 100).round()}\'inde ${bigCorrectionPx.round()} px\'ten '
              'büyük düzeltme yaptın (ortalama ${avgBig.round()} px ≈${_deg(avgBig)}). '
              'Hedefi geçme ya da kısa kalma; flick\'i hedefin üstünde bitir.',
          exercise: _exercise(WorkshopMap.trainingAim),
          category: TrainingCategory.correction,
          maps: const [WorkshopMap.trainingAim, WorkshopMap.aimBotz],
          evidence: evidence,
        ),
      ));
    }

    if (killRate < killRateLimit) {
      scored.add((
        killRateLimit / math.max(killRate, 10),
        Recommendation(
          title: 'Atış disiplini',
          reason: isVideo
              ? 'Atış serilerinin yalnızca %${killRate.round()}\'i kill ile bitti. Ateş etmeden '
                  'önce tamamen dur (counter-strafe) ve sprey kontrolünü çalış.'
              : 'İlk atış isabet oranın %${killRate.round()}. Atmadan önce tamamen durmaya odaklan.',
          exercise: _exercise(WorkshopMap.recoilMaster),
          category: TrainingCategory.spray,
          maps: const [WorkshopMap.recoilMaster, WorkshopMap.csstats],
          evidence: evidence,
        ),
      ));
    }

    if (scored.isEmpty) {
      return [
        Recommendation(
          title: 'Formu koru',
          reason: 'Metriklerin hedef aralıkta: nişanın ortalama ${avgOffset.round()} px uzaktaydı, '
              'kill oranın %${killRate.round()}. Kısa bir bakım rutiniyle devam et.',
          exercise: _exercise(WorkshopMap.aimBotz),
          category: TrainingCategory.correction,
          maps: const [WorkshopMap.aimBotz, WorkshopMap.recoilMaster],
          evidence: evidence,
        ),
      ];
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final s in scored) s.$2];
  }

  static Recommendation _weakMap(MapPerformance p) {
    final kd = p.kd == null ? '' : ', K/D ${p.kd!.toStringAsFixed(2).replaceAll('.', ',')}';
    return Recommendation(
      title: 'Zayıf harita: ${p.map}',
      reason: '${p.map}\'da kazanma oranın %${p.winRate!.round()}$kd; genel ortalamanın '
          '${p.winRateDiff!.abs().round()} puan altında. Maçtan önce bu haritanın '
          'açılarını prefire rotasıyla çalış.',
      exercise: 'Yprac Hub: ${p.map} prefire rotasını nişanı kafa hizasında tutarak temizle – 15 dk.',
      category: TrainingCategory.crosshairPlacement,
      maps: const [WorkshopMap.yprac, WorkshopMap.aimHub5e],
      evidence: '${p.totalMatches} maç · FACEIT',
    );
  }

  static String _exercise(WorkshopMap m) => '${m.name}: ${m.drill}';

  static String _evidence(List<FightAnalysis> fights, bool simulated) {
    final analyses = fights.map((f) => f.analysisId).toSet().length;
    return '$analyses analiz · ${fights.length} çatışma${simulated ? ' · simülasyon verisi' : ''}';
  }

  static String _deg(double px) => '${(math.atan(px / 720) * 180 / math.pi).toStringAsFixed(1)}°';
}
