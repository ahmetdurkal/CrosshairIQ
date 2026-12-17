import 'package:crosshair_iq/models/analysis_result.dart';
import 'package:crosshair_iq/models/fight_analysis.dart';
import 'package:crosshair_iq/models/training_item.dart';
import 'package:crosshair_iq/models/workshop_map.dart';
import 'package:crosshair_iq/services/training_coach.dart';
import 'package:flutter_test/flutter_test.dart';

final _t = DateTime(2026, 12, 16);

AnalysisResult _analysis(int id, {bool simulated = false}) => AnalysisResult(
      id: id,
      fileName: 'clip$id.mp4',
      source: simulated ? AnalysisSource.demo : AnalysisSource.video,
      fileSizeBytes: 1,
      mapName: 'Mirage',
      overallScore: 50,
      simulated: simulated,
      createdAt: _t,
    );

FightAnalysis _fight(
  int analysisId, {
  double offset = 0,
  int ms = 0,
  double correction = 0,
  bool kill = true,
}) =>
    FightAnalysis(
      analysisId: analysisId,
      round: 1,
      description: '',
      preAimOffsetX: offset,
      timeToTargetMs: ms,
      correctionPx: correction,
      shotResult: kill ? ShotResult.hit : ShotResult.noKill,
      videoTimeMs: 1000,
      createdAt: _t,
      updatedAt: _t,
    );

void main() {
  test('Veri yoksa başlangıç rutini ve video yükleme kısayolu', () {
    final recs = TrainingCoach.recommend(fights: const [], analyses: const []);
    expect(recs, hasLength(1));
    expect(recs.single.needsData, isTrue);
    expect(recs.single.maps, contains(WorkshopMap.aimBotz));
  });

  test('Gerçek ölçümlerden öncelik sırasıyla öneri ve harita', () {
    final fights = [
      _fight(1, offset: 300, ms: 400, correction: 60, kill: false),
      _fight(1, offset: 250, ms: 380, correction: 45, kill: false),
      _fight(2, offset: 200, ms: 350, correction: 10, kill: true),
    ];
    final recs = TrainingCoach.recommend(fights: fights, analyses: [_analysis(1), _analysis(2)]);
    final titles = recs.map((r) => r.title).toList();
    // Sapma 250 px (sınırın ~3 katı) en büyük sorun.
    expect(titles.first, 'Nişan yerleşimini iyileştir');
    expect(titles, containsAll(['Flick hızını artır', 'Düzeltmeleri azalt', 'Atış disiplini']));
    expect(recs.first.maps.first, WorkshopMap.yprac);
    expect(recs.first.evidence, '2 analiz · 3 çatışma');
    expect(recs.first.reason, contains('250 px'));
    final spray = recs.firstWhere((r) => r.title == 'Atış disiplini');
    expect(spray.reason, contains('%33'));
    expect(spray.maps.first, WorkshopMap.recoilMaster);
  });

  test('Gerçek veri varken simülasyon verisi kullanılmaz', () {
    final recs = TrainingCoach.recommend(
      fights: [
        _fight(1, offset: 10, ms: 0, kill: true),
        _fight(9, offset: 900, ms: 900, correction: 99, kill: false), // simülasyon
      ],
      analyses: [_analysis(1), _analysis(9, simulated: true)],
    );
    expect(recs.single.title, 'Formu koru');
    expect(recs.single.evidence, '1 analiz · 1 çatışma');
  });

  test('Yalnızca simülasyon varsa etiketlenir', () {
    final recs = TrainingCoach.recommend(
      fights: [_fight(9, offset: 200)],
      analyses: [_analysis(9, simulated: true)],
    );
    expect(recs.first.evidence, endsWith('simülasyon verisi'));
  });

  test('3+ kez tekrarlanan hata için kategorisine uygun harita', () {
    final recs = TrainingCoach.recommend(
      fights: const [],
      analyses: const [],
      items: [
        TrainingItem(
          id: 1,
          title: 'Sprey dağılıyor',
          category: TrainingCategory.spray,
          occurrences: 3,
          createdAt: _t,
        ),
      ],
    );
    final r = recs.last;
    expect(r.title, 'Tekrarlayan hata: Sprey dağılıyor');
    expect(r.maps.first, WorkshopMap.recoilMaster);
    expect(r.exercise, startsWith('Recoil Master:'));
  });

  test('Katalog: benzersiz kimlikler, Steam adresi ve metinden bulma', () {
    final ids = WorkshopMap.catalog.map((m) => m.id).toSet();
    expect(ids, hasLength(WorkshopMap.catalog.length));
    expect(WorkshopMap.aimBotz.url.toString(),
        'https://steamcommunity.com/sharedfiles/filedetails/?id=3070244462');
    expect(WorkshopMap.findIn('Aim Botz: 500 kill'), WorkshopMap.aimBotz);
    expect(WorkshopMap.findIn('Deathmatch 10 dk'), isNull);
    for (final c in TrainingCategory.values) {
      expect(WorkshopMap.forCategory(c), isNotEmpty, reason: c.name);
    }
  });
}
