import 'json_utils.dart';

/// GET /players?nickname={nickname} ve GET /players/{id} yanıtı.
class FaceitPlayer {
  const FaceitPlayer({
    required this.playerId,
    required this.nickname,
    this.avatar,
    this.country,
    this.skillLevel,
    this.elo,
  });

  final String playerId;
  final String nickname;
  final String? avatar;

  /// İki harfli ülke kodu (ör. "tr").
  final String? country;

  /// CS2 FACEIT seviyesi (1-10).
  final int? skillLevel;
  final int? elo;

  /// Hesapta CS2 profili var mı?
  bool get hasCs2 => skillLevel != null || elo != null;

  factory FaceitPlayer.fromJson(Map<String, dynamic> json) {
    final cs2 = asMap(asMap(json['games'])?['cs2']);
    return FaceitPlayer(
      playerId: json['player_id'] as String,
      nickname: json['nickname'] as String,
      avatar: nonEmpty(json['avatar']),
      country: nonEmpty(json['country']),
      skillLevel: parseInt(cs2?['skill_level']),
      elo: parseInt(cs2?['faceit_elo']),
    );
  }
}

/// GET /players/{id}/stats/cs2 -> "lifetime" bölümü.
class FaceitLifetimeStats {
  const FaceitLifetimeStats({
    required this.matches,
    required this.wins,
    required this.winRate,
    required this.kd,
    required this.avgHs,
    required this.currentWinStreak,
    required this.longestWinStreak,
    required this.recentResults,
  });

  final int matches;
  final int wins;

  /// 0-100
  final double winRate;
  final double kd;

  /// 0-100
  final double avgHs;
  final int currentWinStreak;
  final int longestWinStreak;

  /// Son maç sonuçları, en yeni en başta (true = galibiyet).
  final List<bool> recentResults;

  static const empty = FaceitLifetimeStats(
    matches: 0,
    wins: 0,
    winRate: 0,
    kd: 0,
    avgHs: 0,
    currentWinStreak: 0,
    longestWinStreak: 0,
    recentResults: [],
  );

  factory FaceitLifetimeStats.fromJson(Map<String, dynamic> json) {
    final l = asMap(json['lifetime']) ?? const <String, dynamic>{};
    final matches = parseInt(l['Matches']) ?? 0;
    final wins = parseInt(l['Wins']) ?? 0;
    return FaceitLifetimeStats(
      matches: matches,
      wins: wins,
      winRate: parseDouble(l['Win Rate %']) ??
          (matches == 0 ? 0 : wins / matches * 100),
      kd: parseDouble(l['Average K/D Ratio']) ?? parseDouble(l['K/D Ratio']) ?? 0,
      avgHs: parseDouble(l['Average Headshots %']) ?? 0,
      currentWinStreak: parseInt(l['Current Win Streak']) ?? 0,
      longestWinStreak: parseInt(l['Longest Win Streak']) ?? 0,
      recentResults: [
        for (final r in asList(l['Recent Results'])) parseInt(r) == 1,
      ],
    );
  }
}
