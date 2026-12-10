import 'json_utils.dart';

/// Maç listesindeki bir FACEIT CS2 maçı.
///
/// Temel bilgiler (tarih, skor, sonuç) GET /players/{id}/history'den gelir.
/// Harita ve oyuncunun kişisel istatistikleri (K/D/A, HS%) maç geçmişinde
/// bulunmadığı için ayrıca oyuncu maç istatistiklerinden birleştirilir
/// ([withPlayerStats]).
class FaceitMatch {
  const FaceitMatch({
    required this.matchId,
    required this.date,
    required this.map,
    this.won,
    this.ownScore,
    this.enemyScore,
    this.kills,
    this.deaths,
    this.assists,
    this.hsPercent,
    this.kd,
    this.competition = '',
  });

  final String matchId;
  final DateTime date;
  final String map;

  /// null => sonuç bilinmiyor (ör. iptal edilen maç).
  final bool? won;
  final int? ownScore;
  final int? enemyScore;
  final int? kills;
  final int? deaths;
  final int? assists;
  final double? hsPercent;
  final double? kd;
  final String competition;

  bool get hasPlayerStats => kills != null;

  String get scoreText =>
      (ownScore != null && enemyScore != null) ? '$ownScore : $enemyScore' : '—';

  /// History öğesinden üretir. [playerId] oyuncunun hangi takımda (faction)
  /// olduğunu bulmak için kullanılır.
  factory FaceitMatch.fromHistory(Map<String, dynamic> json, String playerId) {
    final teams = asMap(json['teams']) ?? const <String, dynamic>{};
    String? myFaction;
    for (final entry in teams.entries) {
      final players = asList(asMap(entry.value)?['players']);
      if (players.any((p) => asMap(p)?['player_id'] == playerId)) {
        myFaction = entry.key;
        break;
      }
    }
    final results = asMap(json['results']);
    final score = asMap(results?['score']);
    final winner = nonEmpty(results?['winner']);
    final enemyFaction = myFaction == null
        ? null
        : teams.keys.firstWhere((k) => k != myFaction, orElse: () => '');

    return FaceitMatch(
      matchId: json['match_id'] as String,
      date: parseTimestamp(json['finished_at']) ??
          parseTimestamp(json['started_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      map: 'Bilinmiyor',
      won: (winner == null || myFaction == null) ? null : winner == myFaction,
      ownScore: myFaction == null ? null : parseInt(score?[myFaction]),
      enemyScore: enemyFaction == null ? null : parseInt(score?[enemyFaction]),
      competition: nonEmpty(json['competition_name']) ?? '',
    );
  }

  /// Oyuncunun bu maçtaki istatistikleriyle birleştirir. [stats] hem
  /// /players/{id}/games/cs2/stats öğesindeki "stats" nesnesi hem de
  /// /matches/{id}/stats içindeki "player_stats" + harita bilgisi olabilir.
  FaceitMatch withPlayerStats(Map<String, dynamic> stats, {String? mapName}) {
    final result = parseInt(stats['Result']);
    final resolvedWon = won ?? (result == null ? null : result == 1);

    // Skor history'de yoksa "13 / 9" metninden çıkar (büyük skor kazananındır).
    var own = ownScore, enemy = enemyScore;
    final scoreText = nonEmpty(stats['Score']);
    if ((own == null || enemy == null) && scoreText != null && resolvedWon != null) {
      final parts = scoreText.split('/').map((s) => int.tryParse(s.trim())).toList();
      if (parts.length == 2 && parts[0] != null && parts[1] != null) {
        final hi = parts[0]! > parts[1]! ? parts[0]! : parts[1]!;
        final lo = parts[0]! > parts[1]! ? parts[1]! : parts[0]!;
        own = resolvedWon ? hi : lo;
        enemy = resolvedWon ? lo : hi;
      }
    }

    return FaceitMatch(
      matchId: matchId,
      date: date,
      map: mapName ?? (nonEmpty(stats['Map']) != null ? normalizeMapName(stats['Map'] as String) : map),
      won: resolvedWon,
      ownScore: own,
      enemyScore: enemy,
      kills: parseInt(stats['Kills']),
      deaths: parseInt(stats['Deaths']),
      assists: parseInt(stats['Assists']),
      hsPercent: parseDouble(stats['Headshots %']),
      kd: parseDouble(stats['K/D Ratio']),
      competition: competition,
    );
  }
}

/// GET /matches/{match_id}/stats -> skor tablosu.
class FaceitMatchDetail {
  const FaceitMatchDetail({
    required this.map,
    required this.rounds,
    required this.teams,
  });

  final String map;
  final int? rounds;
  final List<FaceitTeamStats> teams;

  factory FaceitMatchDetail.fromJson(Map<String, dynamic> json) {
    final rounds = asList(json['rounds']);
    if (rounds.isEmpty) {
      return const FaceitMatchDetail(map: 'Bilinmiyor', rounds: null, teams: []);
    }
    final first = asMap(rounds.first) ?? const <String, dynamic>{};
    final roundStats = asMap(first['round_stats']);
    return FaceitMatchDetail(
      map: normalizeMapName(roundStats?['Map'] as String?),
      rounds: parseInt(roundStats?['Rounds']),
      teams: [
        for (final t in asList(first['teams']))
          if (asMap(t) != null) FaceitTeamStats.fromJson(asMap(t)!),
      ],
    );
  }

  /// Oyuncunun kendi satırı.
  FaceitPlayerMatchStats? playerRow(String playerId) {
    for (final t in teams) {
      for (final p in t.players) {
        if (p.playerId == playerId) return p;
      }
    }
    return null;
  }
}

class FaceitTeamStats {
  const FaceitTeamStats({
    required this.name,
    required this.finalScore,
    required this.won,
    required this.players,
  });

  final String name;
  final int? finalScore;
  final bool won;
  final List<FaceitPlayerMatchStats> players;

  factory FaceitTeamStats.fromJson(Map<String, dynamic> json) {
    final ts = asMap(json['team_stats']) ?? const <String, dynamic>{};
    final players = [
      for (final p in asList(json['players']))
        if (asMap(p) != null) FaceitPlayerMatchStats.fromJson(asMap(p)!),
    ]..sort((a, b) => (b.kills ?? 0).compareTo(a.kills ?? 0));
    return FaceitTeamStats(
      name: nonEmpty(ts['Team']) ?? 'Takım',
      finalScore: parseInt(ts['Final Score']),
      won: parseInt(ts['Team Win']) == 1,
      players: players,
    );
  }
}

class FaceitPlayerMatchStats {
  const FaceitPlayerMatchStats({
    required this.playerId,
    required this.nickname,
    required this.raw,
    this.kills,
    this.deaths,
    this.assists,
    this.hsPercent,
    this.kd,
    this.adr,
    this.mvps,
  });

  final String playerId;
  final String nickname;
  final int? kills;
  final int? deaths;
  final int? assists;
  final double? hsPercent;
  final double? kd;
  final double? adr;
  final int? mvps;

  /// Ham "player_stats" nesnesi (maç listesine birleştirmek için).
  final Map<String, dynamic> raw;

  factory FaceitPlayerMatchStats.fromJson(Map<String, dynamic> json) {
    final s = asMap(json['player_stats']) ?? const <String, dynamic>{};
    return FaceitPlayerMatchStats(
      playerId: (json['player_id'] as String?) ?? '',
      nickname: (json['nickname'] as String?) ?? '?',
      raw: s,
      kills: parseInt(s['Kills']),
      deaths: parseInt(s['Deaths']),
      assists: parseInt(s['Assists']),
      hsPercent: parseDouble(s['Headshots %']),
      kd: parseDouble(s['K/D Ratio']),
      adr: parseDouble(s['ADR']),
      mvps: parseInt(s['MVPs']),
    );
  }
}
