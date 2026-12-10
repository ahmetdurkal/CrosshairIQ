import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/faceit_match.dart';
import '../models/faceit_player.dart';
import '../services/api_key_store.dart';
import '../services/faceit_api.dart';
import 'user_provider.dart';

// ---------------------------------------------------------------------------
// API anahtarı
// ---------------------------------------------------------------------------

final apiKeyStoreProvider = Provider<ApiKeyStore>((ref) => ApiKeyStore());

/// Güvenli depodaki (veya --dart-define ile verilen) FACEIT API anahtarı.
class ApiKeyNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() => ref.read(apiKeyStoreProvider).read();

  Future<void> save(String key) async {
    await ref.read(apiKeyStoreProvider).write(key);
    state = AsyncData(key);
  }

  Future<void> clear() async {
    await ref.read(apiKeyStoreProvider).delete();
    state = const AsyncData(null);
  }
}

final apiKeyProvider = AsyncNotifierProvider<ApiKeyNotifier, String?>(ApiKeyNotifier.new);

// ---------------------------------------------------------------------------
// API istemcisi
// ---------------------------------------------------------------------------

/// Anahtardan istemci üreten fabrika. Testlerde sahte API ile değiştirilir.
final faceitApiFactoryProvider =
    Provider<FaceitApi Function(String apiKey)>((ref) => (key) => FaceitApi(key));

/// Anahtar yoksa null.
final faceitApiProvider = Provider<FaceitApi?>((ref) {
  final key = ref.watch(apiKeyProvider).valueOrNull;
  return key == null ? null : ref.watch(faceitApiFactoryProvider)(key);
});

/// Bağlı oyuncunun id'si. Sadece id değişince yeniden istek atılsın diye
/// `select` ile izlenir.
final _playerIdProvider =
    Provider<String?>((ref) => ref.watch(userProvider.select((u) => u.valueOrNull?.playerId)));

FaceitApi _requireApi(Ref ref) {
  final api = ref.watch(faceitApiProvider);
  if (api == null) throw const FaceitException('FACEIT API anahtarı bulunamadı.', statusCode: 401);
  return api;
}

String _requirePlayer(Ref ref) {
  final id = ref.watch(_playerIdProvider);
  if (id == null) throw const FaceitException('FACEIT hesabı bağlı değil.');
  return id;
}

// ---------------------------------------------------------------------------
// Veriler
// ---------------------------------------------------------------------------

/// Genel Bakış: güncel profil (ELO, seviye) + genel istatistikler.
class FaceitOverview {
  const FaceitOverview({required this.player, required this.stats});
  final FaceitPlayer player;
  final FaceitLifetimeStats stats;
}

final faceitOverviewProvider = FutureProvider<FaceitOverview>((ref) async {
  final api = _requireApi(ref);
  final playerId = _requirePlayer(ref);
  final results = await Future.wait([
    api.playerById(playerId),
    api.lifetimeStats(playerId),
  ]);
  return FaceitOverview(
    player: results[0] as FaceitPlayer,
    stats: results[1] as FaceitLifetimeStats,
  );
});

/// Son 30 CS2 maçı (en yeni en üstte).
final faceitMatchesProvider = FutureProvider<List<FaceitMatch>>((ref) async {
  final api = _requireApi(ref);
  final playerId = _requirePlayer(ref);
  final matches = await api.recentMatches(playerId);
  return matches..sort((a, b) => b.date.compareTo(a.date));
});

/// Maç detayı (skor tablosu).
final faceitMatchDetailProvider =
    FutureProvider.family<FaceitMatchDetail, String>((ref, matchId) async {
  return _requireApi(ref).matchDetail(matchId);
});

/// Liste içinden tek maç (detay ekranı başlığı için).
final faceitMatchByIdProvider = Provider.family<FaceitMatch?, String>((ref, id) {
  final list = ref.watch(faceitMatchesProvider).valueOrNull ?? const [];
  return list.where((m) => m.matchId == id).firstOrNull;
});
