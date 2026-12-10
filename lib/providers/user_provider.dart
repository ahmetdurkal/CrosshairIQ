import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_profile.dart';
import '../services/faceit_api.dart';
import 'faceit_provider.dart';
import 'repository_providers.dart';

/// Bağlı FACEIT hesabı. `null` => bağlanmamış (Bağlan ekranı gösterilir).
class UserNotifier extends AsyncNotifier<UserProfile?> {
  @override
  Future<UserProfile?> build() => ref.read(userRepositoryProvider).getProfile();

  /// Nickname'i FACEIT'te doğrular, player_id'yi alır, anahtarı güvenli
  /// depoya ve profili veritabanına yazar. Hata olursa [FaceitException] fırlatır
  /// ve hiçbir şey kaydedilmez.
  Future<void> connect({required String nickname, required String apiKey}) async {
    final api = ref.read(faceitApiFactoryProvider)(apiKey);
    final player = await api.playerByNickname(nickname);
    if (!player.hasCs2) {
      throw FaceitException('${player.nickname} hesabında CS2 profili bulunamadı.');
    }

    final profile = UserProfile(
      nickname: player.nickname,
      playerId: player.playerId,
      avatar: player.avatar,
      country: player.country,
      skillLevel: player.skillLevel,
      elo: player.elo,
      createdAt: DateTime.now(),
    );
    await ref.read(apiKeyProvider.notifier).save(apiKey);
    await ref.read(userRepositoryProvider).save(profile);
    state = AsyncData(profile);
  }

  /// Hesap bağlantısını kaldırır. Analizler ve çalışma planı cihazda kalır.
  Future<void> disconnect() async {
    await ref.read(userRepositoryProvider).clear();
    state = const AsyncData(null);
  }
}

final userProvider = AsyncNotifierProvider<UserNotifier, UserProfile?>(UserNotifier.new);
