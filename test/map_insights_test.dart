import 'package:crosshair_iq/models/analysis_result.dart';
import 'package:crosshair_iq/models/faceit_match.dart';
import 'package:crosshair_iq/models/faceit_player.dart';
import 'package:crosshair_iq/models/fight_analysis.dart';
import 'package:crosshair_iq/services/map_insights.dart';
import 'package:crosshair_iq/services/training_coach.dart';
import 'package:flutter_test/flutter_test.dart';

FaceitMatch _m(int i, String map, bool won, {double kd = 1.0, double hs = 45}) => FaceitMatch(
      matchId: 'm$i',
      date: DateTime(2026, 12, 10 - i),
      map: map,
      won: won,
      kills: 20,
      deaths: 20,
      assists: 3,
      kd: kd,
      hsPercent: hs,
    );

const _lifetime = FaceitLifetimeStats(
  matches: 263,
  wins: 147,
  winRate: 56,
  kd: 1.2,
  avgHs: 48,
  currentWinStreak: 0,
  longestWinStreak: 5,
  recentResults: [],
  maps: [
    FaceitMapSegment(map: 'Mirage', matches: 120, wins: 79, winRate: 66, kd: 1.32, avgHs: 51),
    FaceitMapSegment(map: 'Inferno', matches: 80, wins: 32, winRate: 40, kd: 0.91, avgHs: 42),
    FaceitMapSegment(map: 'Dust II', matches: 60, wins: 33, winRate: 55, kd: 1.15, avgHs: 49),
    FaceitMapSegment(map: 'Ancient', matches: 3, wins: 2, winRate: 67),
  ],
);

void main() {
  test('FACEIT segments: yalnızca haritalar, normalize ad, en çok maç başta', () {
    final s = FaceitLifetimeStats.fromJson({
      'lifetime': {'Matches': '10', 'Wins': '5'},
      'segments': [
        {
          'label': 'de_inferno',
          'type': 'Map',
          'mode': '5v5',
          'stats': {'Matches': '12', 'Wins': '4', 'Win Rate %': '33', 'Average K/D Ratio': '0.9'},
        },
        {
          'label': 'de_dust2',
          'type': 'Map',
          'mode': '5v5',
          'stats': {'Matches': '30', 'Wins': '18', 'Average Headshots %': '47'},
        },
        {
          'label': 'de_dust2',
          'type': 'Map',
          'mode': '2v2',
          'stats': {'Matches': '4', 'Wins': '1'},
        },
        {'label': 'Solo', 'type': 'Mode', 'stats': {'Matches': '99'}},
        {'label': 'de_nuke', 'type': 'Map', 'stats': {'Matches': '0'}},
      ],
    });
    expect(s.maps.map((m) => m.map), ['Dust II', 'Inferno']);
    expect(s.maps.first.matches, 30);
    expect(s.maps.first.winRate, 60); // Win Rate % yoksa wins / matches
    expect(s.maps.first.avgHs, 47);
    expect(s.maps.last.kd, 0.9);
  });

  test('Güçlü / zayıf / az veri ve en iyi / en zayıf harita', () {
    final r = MapInsights.build(
      lifetime: _lifetime,
      matches: [
        _m(0, 'Inferno', false),
        _m(1, 'Inferno', false),
        _m(2, 'Inferno', true),
        _m(3, 'Mirage', true),
        _m(4, 'Bilinmiyor', true),
      ],
    );
    expect(r.maps.map((m) => m.map), ['Mirage', 'Inferno', 'Dust II', 'Ancient']);
    expect(r.byName('Mirage')!.strength, MapStrength.strong);
    expect(r.byName('Inferno')!.strength, MapStrength.weak);
    expect(r.byName('Dust II')!.strength, MapStrength.average);
    expect(r.byName('Ancient')!.strength, MapStrength.unknown);
    expect(r.best!.map, 'Mirage');
    expect(r.worst!.map, 'Inferno');
    expect(r.byName('Inferno')!.recentForm, [false, false, true]);
    expect(r.byName('Inferno')!.winRateDiff, -16);
  });

  test('FACEIT tüm zamanlar yoksa son maçlardan hesaplanır', () {
    final matches = [
      for (var i = 0; i < 6; i++) _m(i, 'Nuke', i < 5),
      for (var i = 6; i < 12; i++) _m(i, 'Vertigo', i == 6),
    ];
    final r = MapInsights.build(matches: matches);
    expect(r.baselineWinRate, 50);
    expect(r.byName('Nuke')!.winRate!.round(), 83);
    expect(r.byName('Nuke')!.strength, MapStrength.strong);
    expect(r.worst!.map, 'Vertigo');
  });

  test('Aim: haritadaki gerçek analizler simülasyona tercih edilir', () {
    final now = DateTime(2026, 12, 1);
    AnalysisResult a(int id, String map, bool sim) => AnalysisResult(
          id: id,
          fileName: 'f$id.mp4',
          source: AnalysisSource.video,
          fileSizeBytes: 1,
          mapName: map,
          overallScore: 60,
          simulated: sim,
          createdAt: now,
        );
    FightAnalysis f(int analysisId, double off) => FightAnalysis(
          analysisId: analysisId,
          round: 1,
          description: '',
          preAimNote: '',
          preAimOffsetX: off,
          preAimOffsetY: 0,
          timingNote: '',
          timeToTargetMs: 200,
          correctionNote: '',
          correctionPx: 5,
          shotNote: '',
          shotResult: ShotResult.hit,
          createdAt: now,
          updatedAt: now,
        );
    final r = MapInsights.build(
      lifetime: _lifetime,
      analyses: [a(1, 'Inferno', true), a(2, 'Inferno', false), a(3, 'Mirage', true)],
      fights: [f(1, 300), f(2, 100), f(2, 120), f(3, 50)],
    );
    final inferno = r.byName('Inferno')!;
    expect(inferno.analyses.length, 2);
    expect(inferno.aimSimulated, isFalse);
    expect(inferno.aim!.total, 2);
    expect(inferno.aim!.avgOffset, 110);
    expect(MapInsights.notes(inferno, baselineHs: 48).join(' '), contains('110 px'));
    final mirage = r.byName('Mirage')!;
    expect(mirage.aimSimulated, isTrue);
    expect(mirage.aim!.total, 1);
  });

  test('Koç zayıf harita için prefire önerisi ekler', () {
    final report = MapInsights.build(lifetime: _lifetime);
    final recs = TrainingCoach.recommend(fights: const [], analyses: const [], maps: report);
    final weak = recs.where((r) => r.title == 'Zayıf harita: Inferno').single;
    expect(weak.reason, contains('%40'));
    expect(weak.reason, contains('16 puan'));
    expect(weak.maps.first.name, 'Yprac Hub');
  });
}
