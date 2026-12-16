// Model ayrıştırma, analiz motoru ve doğrulama mantığı için birim testleri.
// Çalıştırmak için: flutter test
import 'package:crosshair_iq/models/analysis_result.dart';
import 'package:crosshair_iq/models/faceit_match.dart';
import 'package:crosshair_iq/models/faceit_player.dart';
import 'package:crosshair_iq/models/fight_analysis.dart';
import 'package:crosshair_iq/models/json_utils.dart';
import 'package:crosshair_iq/models/stats.dart';
import 'package:crosshair_iq/models/training_item.dart';
import 'package:crosshair_iq/services/analysis_server.dart';
import 'package:crosshair_iq/services/demo_analyzer.dart';
import 'package:crosshair_iq/services/media/frame_session.dart';
import 'package:crosshair_iq/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FACEIT JSON ayrıştırma', () {
    test('Oyuncu: player_id, seviye ve ELO', () {
      final p = FaceitPlayer.fromJson({
        'player_id': 'abc-123',
        'nickname': 'tester',
        'avatar': '',
        'country': 'tr',
        'games': {
          'cs2': {'skill_level': 8, 'faceit_elo': 1820},
        },
      });
      expect(p.playerId, 'abc-123');
      expect(p.avatar, isNull); // boş metin null kabul edilir
      expect(p.skillLevel, 8);
      expect(p.elo, 1820);
      expect(p.hasCs2, isTrue);
    });

    test('Genel istatistikler metin sayıları çevirir', () {
      final s = FaceitLifetimeStats.fromJson({
        'lifetime': {
          'Matches': '120',
          'Wins': '66',
          'Win Rate %': '55',
          'Average K/D Ratio': '1.18',
          'Average Headshots %': '47',
          'Recent Results': ['1', '0', '1'],
        },
      });
      expect(s.matches, 120);
      expect(s.winRate, 55);
      expect(s.kd, 1.18);
      expect(s.avgHs, 47);
      expect(s.recentResults, [true, false, true]);
    });

    test('Maç geçmişi: oyuncunun takımına göre skor ve sonuç', () {
      final m = FaceitMatch.fromHistory({
        'match_id': '1-xyz',
        'finished_at': 1765000000,
        'competition_name': 'CS2 5v5',
        'teams': {
          'faction1': {
            'players': [
              {'player_id': 'someone'},
            ],
          },
          'faction2': {
            'players': [
              {'player_id': 'me'},
            ],
          },
        },
        'results': {
          'winner': 'faction2',
          'score': {'faction1': 9, 'faction2': 13},
        },
      }, 'me');
      expect(m.won, isTrue);
      expect(m.scoreText, '13 : 9');
      expect(m.map, 'Bilinmiyor'); // history'de harita yok

      final merged = m.withPlayerStats({
        'Map': 'de_dust2',
        'Kills': '24',
        'Deaths': '15',
        'Assists': '3',
        'Headshots %': '54',
        'K/D Ratio': '1.6',
      });
      expect(merged.map, 'Dust II');
      expect(merged.kills, 24);
      expect(merged.hsPercent, 54);
    });

    test('Skor history\'de yoksa "13 / 9" metninden çıkarılır', () {
      final m = FaceitMatch(matchId: 'x', date: DateTime(2026), map: 'Bilinmiyor')
          .withPlayerStats({'Result': '0', 'Score': '13 / 9', 'Map': 'de_mirage'});
      expect(m.won, isFalse);
      expect(m.ownScore, 9);
      expect(m.enemyScore, 13);
    });

    test('Maç detayı: skor tablosu ve oyuncu satırı', () {
      final d = FaceitMatchDetail.fromJson({
        'rounds': [
          {
            'round_stats': {'Map': 'de_inferno', 'Rounds': '22'},
            'teams': [
              {
                'team_stats': {'Team': 'team_a', 'Final Score': '13', 'Team Win': '1'},
                'players': [
                  {
                    'player_id': 'me',
                    'nickname': 'tester',
                    'player_stats': {'Kills': '20', 'Deaths': '12', 'ADR': '91.5'},
                  },
                ],
              },
            ],
          },
        ],
      });
      expect(d.map, 'Inferno');
      expect(d.teams.single.won, isTrue);
      expect(d.playerRow('me')!.adr, 91.5);
    });

    test('Zaman damgası saniye/milisaniye ayrımı', () {
      expect(parseTimestamp(1765000000)!.year, 2025);
      expect(parseTimestamp(1765000000000)!.year, 2025);
    });
  });

  group('Analiz motoru', () {
    const analyzer = DemoAnalyzer(stepDuration: Duration.zero);

    test('Uzantıya göre kaynak türü', () {
      expect(DemoAnalyzer.sourceFor(const UploadedFile(name: 'a.DEM', sizeBytes: 1)), AnalysisSource.demo);
      expect(DemoAnalyzer.sourceFor(const UploadedFile(name: 'a.mp4', sizeBytes: 1)), AnalysisSource.video);
      expect(DemoAnalyzer.sourceFor(const UploadedFile(name: 'a.zip', sizeBytes: 1)), isNull);
    });

    test('Aynı dosya aynı raporu üretir, ilerleme adımları bildirilir', () async {
      const f = UploadedFile(name: 'mirage_scrim.dem', sizeBytes: 123456);
      final progress = <AnalysisProgress>[];
      final a = await analyzer.analyze(f, onProgress: progress.add);
      final b = await analyzer.analyze(f);

      expect(progress.last.fraction, 1);
      expect(a.result.mapName, 'Mirage'); // dosya adından tahmin
      expect(a.result.simulated, isTrue);
      expect(a.duels.length, inInclusiveRange(6, 10));
      expect(a.duels.map((d) => d.preAimOffsetX), b.duels.map((d) => d.preAimOffsetX));
      expect(a.result.overallScore, inInclusiveRange(0, 100));
      for (final d in a.duels) {
        expect(d.preAimNote, isNotEmpty);
        expect(d.timingNote, isNotEmpty);
        expect(d.correctionNote, isNotEmpty);
        expect(d.shotNote, isNotEmpty);
      }
    });

    test('Video: sunucu sonucundan gerçek rapor ve gerçek anlardan 4 kare', () async {
      final fake = _FakeFrames(60000);
      final uploads = <double>[];
      final a = DemoAnalyzer(
        openFrames: (_) async => fake,
        videoEngine: (file, {onUpload}) async {
          for (final f in [0.5, 1.0]) {
            uploads.add(f);
            onUpload?.call(f);
          }
          return VideoAnalysisResponse.fromJson(_serverJson);
        },
      );
      final labels = <String>[];
      final draft = await a.analyze(
        const UploadedFile(name: 'mirage_clip.mp4', sizeBytes: 999),
        onProgress: (p) => labels.add(p.label),
      );

      expect(draft.result.simulated, isFalse);
      expect(draft.result.mapName, 'Mirage');
      expect(draft.result.overallScore, inInclusiveRange(0, 100));
      expect(labels, contains('Video sunucuya yükleniyor (%50)'));
      expect(labels, contains('Atışlar ve nişan hareketi analiz ediliyor'));
      expect(labels, contains('Çatışma anlarından kareler alınıyor (8/8)'));

      expect(draft.duels, hasLength(2));
      final flick = draft.duels[0];
      expect(flick.title, 'Çatışma 1');
      expect(flick.preAimOffsetX, -302.0);
      expect(flick.timeToTargetMs, 83);
      expect(flick.correctionPx, 44.2);
      expect(flick.isHit, isTrue);
      expect(flick.description, '▶ 0:01 · 3 mermi · Kill');
      expect(flick.correctionNote, contains('overflick'));
      expect(flick.videoTimeMs, 1200);

      final preaim = draft.duels[1];
      expect(preaim.shotResult, ShotResult.noKill);
      expect(preaim.preAimNote, contains('pre-aim'));
      expect(preaim.preAimNote, contains('⚠'));
      expect(preaim.description, contains('düşük güven'));

      // Kareler sunucunun bulduğu anlardan: başlangıç, varış, düzeltme, atış+40.
      expect(fake.times.sublist(0, 4), [1200, 1283, 1317, 1585]);
      expect(fake.times.sublist(4), [2550, 2800, 2940, 3040]);
      expect(fake.closed, isTrue);
      for (final d in draft.duels) {
        expect([d.preAimImage, d.timingImage, d.correctionImage, d.shotImage], everyElement(isNotNull));
      }
    });

    test('Video açılamazsa rapor karesiz oluşur', () async {
      final a = DemoAnalyzer(
        openFrames: (_) async => null,
        videoEngine: (file, {onUpload}) async => VideoAnalysisResponse.fromJson(_serverJson),
      );
      final draft = await a.analyze(const UploadedFile(name: 'x.mkv', sizeBytes: 5));
      expect(draft.duels, hasLength(2));
      expect(draft.duels.every((d) => d.preAimImage == null), isTrue);
    });

    test('Videoda atış yoksa sunucunun uyarısıyla hata verir', () async {
      final a = DemoAnalyzer(
        videoEngine: (file, {onUpload}) async => VideoAnalysisResponse.fromJson(const {
          'engagements': [],
          'warnings': ['Videoda ses yok; atışlar sesten tespit edilemedi.'],
        }),
      );
      await expectLater(
        a.analyze(const UploadedFile(name: 'x.mp4', sizeBytes: 5)),
        throwsA(isA<AnalysisServerException>()
            .having((e) => e.message, 'message', contains('ses yok'))),
      );
    });

    test('Desteklenmeyen dosya hata verir', () {
      expect(
        () => analyzer.analyze(const UploadedFile(name: 'x.txt', sizeBytes: 1)),
        throwsArgumentError,
      );
    });
  });

  group('Modeller ve istatistik', () {
    test('FightAnalysis gidiş-dönüş', () {
      final f = FightAnalysis(
        analysisId: 3,
        round: 4,
        description: 'A kapısı',
        preAimOffsetX: 30,
        preAimOffsetY: 40,
        correctionPx: 12.5,
        shotResult: ShotResult.hit,
        mainImage: 'a.jpg',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final back = FightAnalysis.fromMap(f.toMap());
      expect(back.analysisId, 3);
      expect(back.offsetDistance, 50);
      expect(back.correctionPx, 12.5);
      expect(back.allImages, ['a.jpg']);
    });

    test('AimStats ve boş liste', () {
      FightAnalysis f(int ms, bool hit, double corr) => FightAnalysis(
            analysisId: 1,
            round: 1,
            description: '',
            timeToTargetMs: ms,
            correctionPx: corr,
            shotResult: hit ? ShotResult.hit : ShotResult.miss,
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          );
      final s = AimStats.from([f(200, true, 4), f(400, false, 30)]);
      expect(s.hitRate, 50);
      expect(s.avgTimeMs, 300);
      expect(s.cleanFlicks, 1);
      expect(AimStats.from([]).hitRate, 0);
    });

    test('TrainingItem bool alanı 0/1 olarak saklanır', () {
      final t = TrainingItem(
        title: 'Nişan yerde',
        category: TrainingCategory.crosshairPlacement,
        isCompleted: true,
        createdAt: DateTime(2026),
      );
      expect(t.toMap()['is_completed'], 1);
      expect(TrainingItem.fromMap(t.toMap()).isCompleted, isTrue);
    });
  });

  group('Yardımcılar', () {
    test('Harita adı normalleştirme', () {
      expect(normalizeMapName('de_dust2'), 'Dust II');
      expect(normalizeMapName('de_anubis'), 'Anubis');
      expect(normalizeMapName(null), 'Bilinmiyor');
    });
    test('Ondalık virgül kabul edilir', () {
      expect(Validators.parseDouble('45,5'), 45.5);
      expect(Validators.doubleInRange('101', min: 0, max: 100), isNotNull);
    });
  });
}

class _FakeFrames implements FrameSession {
  _FakeFrames(this.durationMs);
  @override
  final int durationMs;
  final times = <int>[];
  bool closed = false;

  @override
  Future<String?> capture(int ms) async {
    times.add(ms);
    return 'frame_$ms.jpg';
  }

  @override
  Future<void> close() async => closed = true;
}

const _serverJson = <String, dynamic>{
  'version': 1,
  'units': 'ref_px_1080p',
  'duration_ms': 4600,
  'has_audio': true,
  'warnings': <String>[],
  'engagements': [
    {
      'index': 1, 'shot_ms': 1545, 'last_shot_ms': 1745, 'shots': 3,
      'start_ms': 1200, 'entry_ms': 1283, 'correction_ms': 1317, 'flick': true,
      'offset_x': -302.0, 'offset_y': -36.3, 'time_to_target_ms': 83,
      'correction_px': 44.2, 'overflick': true, 'on_target_hold_ms': 262,
      'shot_speed': 0.0, 'moving_at_shot': false, 'kill': true, 'reliable': true,
    },
    {
      'index': 2, 'shot_ms': 3000, 'last_shot_ms': 3000, 'shots': 1,
      'start_ms': 3000, 'entry_ms': 3000, 'correction_ms': 3000, 'flick': false,
      'offset_x': 0.0, 'offset_y': 0.0, 'time_to_target_ms': 0,
      'correction_px': 0.0, 'overflick': false, 'on_target_hold_ms': 1195,
      'shot_speed': 0.0, 'moving_at_shot': false, 'kill': false, 'reliable': false,
    },
  ],
};
