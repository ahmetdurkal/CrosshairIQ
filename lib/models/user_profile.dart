/// Bağlı FACEIT hesabı. Tabloda her zaman tek satır (id = 1) tutulur.
/// API anahtarı burada DEĞİL, güvenli depolamada saklanır (bkz. ApiKeyStore).
class UserProfile {
  const UserProfile({
    required this.nickname,
    required this.playerId,
    this.avatar,
    this.country,
    this.skillLevel,
    this.elo,
    required this.createdAt,
  });

  final String nickname;
  final String playerId;
  final String? avatar;
  final String? country;
  final int? skillLevel;
  final int? elo;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        'id': 1,
        'nickname': nickname,
        'player_id': playerId,
        'avatar': avatar,
        'country': country,
        'skill_level': skillLevel,
        'elo': elo,
        'created_at': createdAt.toIso8601String(),
      };

  factory UserProfile.fromMap(Map<String, Object?> m) => UserProfile(
        nickname: m['nickname'] as String,
        playerId: m['player_id'] as String,
        avatar: m['avatar'] as String?,
        country: m['country'] as String?,
        skillLevel: m['skill_level'] as int?,
        elo: m['elo'] as int?,
        createdAt: DateTime.parse(m['created_at'] as String),
      );
}
