// Uçtan uca ekran testleri: sahte FACEIT API'si, bellek içi repository'ler ve
// sahte dosya seçici ile gerçek widget ağacı telefon boyutunda çalıştırılır.
import 'package:crosshair_iq/app.dart';
import 'package:crosshair_iq/database/app_database.dart';
import 'package:crosshair_iq/database/repositories.dart';
import 'package:crosshair_iq/models/analysis_result.dart';
import 'package:crosshair_iq/models/faceit_match.dart';
import 'package:crosshair_iq/models/faceit_player.dart';
import 'package:crosshair_iq/models/fight_analysis.dart';
import 'package:crosshair_iq/models/training_item.dart';
import 'package:crosshair_iq/models/user_profile.dart';
import 'package:crosshair_iq/providers/analysis_provider.dart';
import 'package:crosshair_iq/providers/faceit_provider.dart';
import 'package:crosshair_iq/providers/repository_providers.dart';
import 'package:crosshair_iq/screens/analysis/upload_screen.dart';
import 'package:crosshair_iq/services/api_key_store.dart';
import 'package:crosshair_iq/services/demo_analyzer.dart';
import 'package:crosshair_iq/services/faceit_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

// ---------------------------------------------------------------- Sahteler --

const _key = 'test-key-0123456789abcdef0123';

class FakeFaceitApi extends FaceitApi {
  FakeFaceitApi({this.failAuth = false}) : super(_key);
  final bool failAuth;

  static const player = FaceitPlayer(
    playerId: 'me',
    nickname: 'tester',
    country: 'tr',
    skillLevel: 8,
    elo: 1820,
  );

  void _check() {
    if (failAuth) throw const FaceitException('API anahtarı geçersiz.', statusCode: 401);
  }

  @override
  Future<FaceitPlayer> playerByNickname(String nickname) async {
    _check();
    if (nickname != 'tester') {
      throw FaceitException('"$nickname" adlı FACEIT oyuncusu bulunamadı.', statusCode: 404);
    }
    return player;
  }

  @override
  Future<FaceitPlayer> playerById(String playerId) async {
    _check();
    return player;
  }

  @override
  Future<FaceitLifetimeStats> lifetimeStats(String playerId) async {
    _check();
    return const FaceitLifetimeStats(
      matches: 412,
      wins: 230,
      winRate: 56,
      kd: 1.21,
      avgHs: 48,
      currentWinStreak: 2,
      longestWinStreak: 9,
      recentResults: [true, true, false, true, false],
      maps: [
        FaceitMapSegment(map: 'Mirage', matches: 120, wins: 79, winRate: 66, kd: 1.32, avgHs: 51),
        FaceitMapSegment(map: 'Inferno', matches: 80, wins: 32, winRate: 40, kd: 0.91, avgHs: 42),
        FaceitMapSegment(map: 'Dust II', matches: 60, wins: 33, winRate: 55, kd: 1.15, avgHs: 49),
        FaceitMapSegment(map: 'Ancient', matches: 3, wins: 2, winRate: 67, kd: 1.4, avgHs: 50),
      ],
    );
  }

  @override
  Future<List<FaceitMatch>> recentMatches(String playerId, {int limit = 30}) async {
    _check();
    return [
      for (var i = 0; i < 8; i++)
        FaceitMatch(
          matchId: 'm$i',
          date: DateTime(2026, 12, 9 - i, 20),
          map: ['Mirage', 'Inferno', 'Dust II', 'Ancient'][i % 4],
          won: i % 3 != 2,
          ownScore: i % 3 != 2 ? 13 : 8,
          enemyScore: i % 3 != 2 ? 9 : 13,
          kills: 18 + i,
          deaths: 14,
          assists: 4,
          hsPercent: 40.0 + i * 2,
          kd: (18 + i) / 14,
        ),
    ];
  }

  @override
  Future<FaceitMatchDetail> matchDetail(String matchId) async {
    _check();
    FaceitPlayerMatchStats row(String id, String nick, int k) => FaceitPlayerMatchStats(
          playerId: id,
          nickname: nick,
          raw: const {},
          kills: k,
          deaths: 15,
          assists: 3,
          kd: k / 15,
          hsPercent: 50,
          adr: 85,
        );
    return FaceitMatchDetail(map: 'Mirage', rounds: 22, teams: [
      FaceitTeamStats(name: 'team_tester', finalScore: 13, won: true, players: [
        row('me', 'tester', 24),
        for (var i = 0; i < 4; i++) row('a$i', 'mate$i', 15 - i),
      ]),
      FaceitTeamStats(name: 'team_enemy', finalScore: 9, won: false, players: [
        for (var i = 0; i < 5; i++) row('b$i', 'enemy$i', 18 - i),
      ]),
    ]);
  }
}

class FakeKeyStore extends ApiKeyStore {
  FakeKeyStore(this.value);
  String? value;
  @override
  bool get hasEnvKey => false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String key) async => value = key;
  @override
  Future<void> delete() async => value = null;
}

class FakeUserRepo implements UserRepository {
  FakeUserRepo(this.profile);
  UserProfile? profile;
  @override
  Future<UserProfile?> getProfile() async => profile;
  @override
  Future<void> save(UserProfile p) async => profile = p;
  @override
  Future<void> clear() async => profile = null;
}

/// Analizler ve çatışmalar aynı bellek içi depoyu paylaşır.
class MemoryStore {
  final analyses = <AnalysisResult>[];
  final fights = <FightAnalysis>[];
  int aId = 0, fId = 0;
}

class FakeAnalysisRepo implements AnalysisRepository {
  FakeAnalysisRepo(this.s);
  final MemoryStore s;
  @override
  Future<List<AnalysisResult>> getAll() async => s.analyses.reversed.toList();
  @override
  Future<AnalysisResult> insert(AnalysisDraft d) async {
    final a = d.result.copyWith(id: ++s.aId);
    s.analyses.add(a);
    for (final f in d.duels) {
      s.fights.add(f.copyWith(id: ++s.fId, analysisId: a.id));
    }
    return a;
  }

  @override
  Future<void> delete(int id) async {
    s.analyses.removeWhere((a) => a.id == id);
    s.fights.removeWhere((f) => f.analysisId == id);
  }
}

class FakeFightRepo implements FightRepository {
  FakeFightRepo(this.s);
  final MemoryStore s;
  @override
  Future<List<FightAnalysis>> getAll() async => [...s.fights];
  @override
  Future<FightAnalysis> insert(FightAnalysis f) async {
    final n = f.copyWith(id: ++s.fId);
    s.fights.add(n);
    return n;
  }

  @override
  Future<FightAnalysis> update(FightAnalysis f) async {
    s.fights[s.fights.indexWhere((e) => e.id == f.id)] = f;
    return f;
  }

  @override
  Future<void> delete(FightAnalysis f) async => s.fights.removeWhere((e) => e.id == f.id);
}

class FakeTrainingRepo implements TrainingRepository {
  final items = <TrainingItem>[];
  int _id = 0;
  @override
  Future<List<TrainingItem>> getAll() async => [...items];
  @override
  Future<int> insert(TrainingItem i) async {
    items.add(i.copyWith(id: ++_id));
    return _id;
  }

  @override
  Future<void> update(TrainingItem i) async => items[items.indexWhere((e) => e.id == i.id)] = i;
  @override
  Future<void> delete(int id) async => items.removeWhere((e) => e.id == id);
}

final _profile = UserProfile(nickname: 'tester', playerId: 'me', createdAt: DateTime(2026));

Widget _app({
  UserProfile? user,
  String? key,
  bool failAuth = false,
  UploadedFile? pickedFile,
}) {
  final store = MemoryStore();
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(AppDatabase.instance),
      userRepositoryProvider.overrideWithValue(FakeUserRepo(user)),
      analysisRepositoryProvider.overrideWithValue(FakeAnalysisRepo(store)),
      fightRepositoryProvider.overrideWithValue(FakeFightRepo(store)),
      trainingRepositoryProvider.overrideWithValue(FakeTrainingRepo()),
      apiKeyStoreProvider.overrideWithValue(FakeKeyStore(key)),
      faceitApiFactoryProvider.overrideWithValue((_) => FakeFaceitApi(failAuth: failAuth)),
      demoAnalyzerProvider.overrideWithValue(
        const DemoAnalyzer(stepDuration: Duration(milliseconds: 300)),
      ),
      filePickerProvider.overrideWithValue(() async => pickedFile),
    ],
    child: const CrosshairIQApp(),
  );
}

// ------------------------------------------------------------- Yardımcılar --

void phone(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 2400); // 360 x 800 dp
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

/// Ekran dışında kalmış olabilecek bir öğeyi görünür yapıp dokunur.
Future<void> tapVisible(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> scrollTo(WidgetTester t, Finder target) async {
  await t.dragUntilVisible(target, find.byType(ListView).first, const Offset(0, -250));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('tr_TR');
  });

  testWidgets('Bağlan: doğrulama, bulunamayan oyuncu ve başarılı bağlantı', (t) async {
    phone(t);
    await t.pumpWidget(_app());
    await t.pumpAndSettle();
    expect(find.text('FACEIT hesabını bağla'), findsOneWidget);
    await scrollTo(t, find.text('Nasıl Çalışır?'));
    expect(find.text('Nasıl Çalışır?'), findsOneWidget);
    await t.drag(find.byType(ListView).first, const Offset(0, 2000)); // başa dön
    await t.pumpAndSettle();

    await tapVisible(t, find.text('Bağlan'));
    expect(find.text('Nickname zorunludur'), findsOneWidget);
    expect(find.text('API anahtarı zorunludur'), findsOneWidget);

    await t.enterText(find.byType(TextFormField).at(0), 'yanlis_nick');
    await t.enterText(find.byType(TextFormField).at(1), _key);
    await tapVisible(t, find.text('Bağlan'));
    expect(find.textContaining('bulunamadı'), findsOneWidget);

    await t.enterText(find.byType(TextFormField).at(0), 'tester');
    await tapVisible(t, find.text('Bağlan'));
    expect(find.text('Genel Bakış'), findsWidgets);
    expect(find.text('412'), findsOneWidget); // Analiz Edilen Maç (lifetime)
    expect(find.text('1820 ELO'), findsOneWidget);
  });

  testWidgets('Genel Bakış ve Maçlar FACEIT verisiyle dolar; maç detayı skor tablosu', (t) async {
    phone(t);
    await t.pumpWidget(_app(user: _profile, key: _key));
    await t.pumpAndSettle();

    expect(find.text('%48'), findsOneWidget); // Ortalama HS%
    expect(find.text('%56'), findsOneWidget); // Win Rate
    expect(find.text('1,21'), findsOneWidget); // K/D
    expect(find.text('HS% Trendi'), findsOneWidget);

    await t.tap(find.text('Maçlar').last);
    await t.pumpAndSettle();
    expect(find.text('Tümü 8'), findsOneWidget);
    await t.tap(find.text('M 2'));
    await t.pumpAndSettle();
    expect(find.text('8 : 13'), findsNWidgets(2));

    await t.tap(find.text('8 : 13').first);
    await t.pumpAndSettle();
    expect(find.text('Maç Detayı'), findsOneWidget);
    expect(find.text('Skor Tablosu'), findsOneWidget);
    expect(find.text('team_tester'), findsOneWidget);
    await scrollTo(t, find.text('team_enemy'));
    expect(find.text('enemy0'), findsOneWidget);
  });

  testWidgets('Geçersiz anahtar: hata ekranı ve "Anahtarı güncelle"', (t) async {
    phone(t);
    await t.pumpWidget(_app(user: _profile, key: _key, failAuth: true));
    await t.pumpAndSettle();
    expect(find.text('FACEIT erişimi reddedildi'), findsOneWidget);
    expect(find.text('Anahtarı güncelle'), findsOneWidget);
  });

  testWidgets('Demo yükle -> Analiz ediliyor -> Aim Analizi raporu', (t) async {
    phone(t);
    await t.pumpWidget(_app(
      user: _profile,
      key: _key,
      pickedFile: const UploadedFile(name: 'mirage_faceit.dem', sizeBytes: 84 * 1024 * 1024),
    ));
    await t.pumpAndSettle();

    await t.tap(find.text('Aim Analizi').last);
    await t.pumpAndSettle();
    expect(find.text('İlk analizini başlat'), findsOneWidget);

    await t.tap(find.text('Demo Yükle'));
    await t.pumpAndSettle();
    expect(find.text('Dosya seç'), findsOneWidget);

    await t.tap(find.text('Dosya seç'));
    await t.pumpAndSettle();
    expect(find.text('mirage_faceit.dem'), findsOneWidget);

    await t.ensureVisible(find.text('Analizi Başlat'));
    await t.pumpAndSettle();
    await t.tap(find.text('Analizi Başlat'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Analiz ediliyor...'), findsOneWidget);

    // 5 adım x 300 ms
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text('Analiz Raporu'), findsOneWidget);
    expect(find.text('Başlangıç Nişanı'), findsOneWidget);
    expect(find.text('Mirage · Demo (.dem) · 84,0 MB'), findsOneWidget);

    await scrollTo(t, find.text('Hedefe Giriş Süresi'));
    await scrollTo(t, find.text('Düzeltme'));
    await scrollTo(t, find.text('Atış Anı'));
    expect(find.text('İlk atış isabeti'), findsOneWidget);

    // Geri dönünce Aim Analizi sekmesinde rapor listelenir.
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Raporlar'), findsOneWidget);
    expect(find.text('mirage_faceit.dem'), findsOneWidget);
  });

  testWidgets('Çalışma Planı: veri yokken başlangıç rutini, atölye haritaları, plana ekle', (t) async {
    phone(t);
    await t.pumpWidget(_app(user: _profile, key: _key));
    await t.pumpAndSettle();

    await t.tap(find.text('Çalışma Planı').last);
    await t.pumpAndSettle();
    expect(find.text('Başlangıç rutini'), findsOneWidget);
    expect(find.text('Video yükle'), findsOneWidget);
    expect(find.text('Önerilen atölye haritaları'), findsWidgets);
    expect(find.text('Aim Botz'), findsWidgets);
    expect(find.text('Recoil Master'), findsWidgets);

    await tapVisible(t, find.text('Plana ekle').first);
    expect(find.text('Planda'), findsOneWidget);

    // FACEIT harita verisine göre zayıf harita önerisi.
    await scrollTo(t, find.text('Zayıf harita: Inferno'));
    expect(find.textContaining('genel ortalamanın 16 puan altında'), findsOneWidget);

    // Plan maddesi Aim Botz egzersizini içerir ve haritaya bağlantı verir.
    await scrollTo(t, find.text('Tekrarlayan Hatalarım'));
    await t.drag(find.byType(ListView).first, const Offset(0, -200));
    await t.pumpAndSettle();
    expect(find.textContaining('Aim Botz: Sabit botlarda'), findsWidgets);

    await scrollTo(t, find.text('Atölye Haritaları'));
    await scrollTo(t, find.text('Movement Hub'));
    expect(find.text('Movement Hub'), findsOneWidget);
  });

  testWidgets('Harita Analizi: en iyi/zayıf harita, liste ve harita detayı', (t) async {
    phone(t);
    await t.pumpWidget(_app(user: _profile, key: _key));
    await t.pumpAndSettle();
    await scrollTo(t, find.text('Haritalar'));
    expect(find.textContaining('En zayıf haritan Inferno'), findsOneWidget);

    await t.tap(find.text('Maçlar').last);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Harita Analizi'));
    await t.pumpAndSettle();
    expect(find.text('Harita Analizi'), findsOneWidget);
    expect(find.text('En iyi harita'), findsOneWidget);
    expect(find.text('Odaklan: Inferno'), findsOneWidget);
    expect(find.text('Yprac Hub'), findsWidgets);
    await scrollTo(t, find.text('Ancient'));
    expect(find.text('Az veri'), findsOneWidget);

    await tapVisible(t, find.text('Dust II').last);
    expect(find.text('Tespitler'), findsOneWidget);
    expect(find.text('Son Form'), findsOneWidget);
    await scrollTo(t, find.text('Bu Haritadaki Maçlar'));
    expect(find.text('Bu Haritadaki Maçlar'), findsOneWidget);
  });

  testWidgets('Desteklenmeyen dosya hata mesajı verir', (t) async {
    phone(t);
    await t.pumpWidget(_app(
      user: _profile,
      key: _key,
      pickedFile: const UploadedFile(name: 'notlar.txt', sizeBytes: 100),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Aim Analizi').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Demo Yükle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dosya seç'));
    await t.pumpAndSettle();
    expect(find.textContaining('Desteklenmeyen dosya türü'), findsOneWidget);
  });
}
