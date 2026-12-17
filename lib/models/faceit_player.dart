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
    this.maps = const [],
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

  /// Harita bazlı tüm zamanlar istatistikleri ("segments", type = Map).
  final List<FaceitMapSegment> maps;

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
      maps: FaceitMapSegment.listFrom(json['segments']),
    );
  }
}

/// GET /players/{id}/stats/cs2 -> "segments" içindeki tek harita.
class FaceitMapSegment {
  const FaceitMapSegment({
    required this.map,
    required this.matches,
    required this.wins,
    required this.winRate,
    this.kd,
    this.avgHs,
    this.avgKills,
  });

  /// Normalize edilmiş ad ("Dust II").
  final String map;
  final int matches;
  final int wins;

  /// 0-100
  final double winRate;
  final double? kd;

  /// 0-100
  final double? avgHs;
  final double? avgKills;

  /// Yalnızca harita segmentleri; aynı harita birden çok modda (5v5, Wingman)
  /// gelirse en çok maç oynanan kayıt tutulur. En çok oynanan en başta.
  static List<FaceitMapSegment> listFrom(Object? segments) {
    final byMap = <String, FaceitMapSegment>{};
    for (final raw in asList(segments)) {
      final seg = asMap(raw);
      if (seg == null) continue;
      final type = nonEmpty(seg['type'])?.toLowerCase();
      if (type != null && type != 'map') continue;
      final label = nonEmpty(seg['label']);
      final s = asMap(seg['stats']);
      if (label == null || s == null) continue;
      final matches = parseInt(s['Matches']) ?? 0;
      if (matches <= 0) continue;
      final wins = parseInt(s['Wins']) ?? 0;
      final m = FaceitMapSegment(
        map: normalizeMapName(label),
        matches: matches,
        wins: wins,
        winRate: parseDouble(s['Win Rate %']) ?? wins / matches * 100,
        kd: parseDouble(s['Average K/D Ratio']) ?? parseDouble(s['K/D Ratio']),
        avgHs: parseDouble(s['Average Headshots %']),
        avgKills: parseDouble(s['Average Kills']),
      );
      final prev = byMap[m.map];
      if (prev == null || prev.matches < m.matches) byMap[m.map] = m;
    }
    return byMap.values.toList()..sort((a, b) => b.matches.compareTo(a.matches));
  }
}
