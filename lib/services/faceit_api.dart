import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/faceit_match.dart';
import '../models/faceit_player.dart';
import '../models/json_utils.dart';

/// Kullanıcıya gösterilebilecek, Türkçe mesajlı API hatası.
class FaceitException implements Exception {
  const FaceitException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  /// Anahtar geçersiz/yetkisiz mi? (Ekran "anahtarı güncelle" önerir.)
  bool get isAuthError => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

/// FACEIT Data API v4 istemcisi.
///
/// Tüm ağ çağrıları bu sınıftan geçer; ekranlar doğrudan HTTP bilmez.
/// Anahtar her istekte `Authorization: Bearer {API_KEY}` olarak gönderilir.
class FaceitApi {
  FaceitApi(this.apiKey, {http.Client? client}) : _client = client ?? http.Client();

  static const baseUrl = 'https://open.faceit.com/data/v4';
  static const _timeout = Duration(seconds: 15);

  /// 27 Eylül 2023 (CS2 çıkışı), Unix saniye.
  static const _cs2ReleaseEpoch = 1695772800;

  final String apiKey;
  final http.Client _client;

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, String>? query,
    String? notFoundMessage,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final http.Response res;
    try {
      res = await _client.get(uri, headers: {
        'Authorization': 'Bearer $apiKey',
        'Accept': 'application/json',
      }).timeout(_timeout);
    } on TimeoutException {
      throw const FaceitException('FACEIT yanıt vermedi (zaman aşımı). Tekrar dene.');
    } catch (_) {
      throw const FaceitException('FACEIT\'e bağlanılamadı. İnternet bağlantını kontrol et.');
    }

    switch (res.statusCode) {
      case 200:
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        return asMap(decoded) ?? const <String, dynamic>{};
      case 401:
      case 403:
        throw FaceitException(
          'API anahtarı geçersiz ya da yetkisiz. Anahtarı kontrol et.',
          statusCode: res.statusCode,
        );
      case 404:
        throw FaceitException(notFoundMessage ?? 'İstenen kayıt FACEIT\'te bulunamadı.',
            statusCode: 404);
      case 429:
        throw const FaceitException('Çok fazla istek atıldı. Birkaç saniye sonra tekrar dene.',
            statusCode: 429);
      default:
        throw FaceitException('FACEIT hatası (${res.statusCode}). Daha sonra tekrar dene.',
            statusCode: res.statusCode);
    }
  }

  /// GET /players?nickname={nickname} -> player_id dahil profil.
  Future<FaceitPlayer> playerByNickname(String nickname) async {
    final json = await _get(
      '/players',
      query: {'nickname': nickname},
      notFoundMessage: '"$nickname" adlı FACEIT oyuncusu bulunamadı. '
          'Büyük/küçük harfe dikkat et.',
    );
    return FaceitPlayer.fromJson(json);
  }

  /// GET /players/{id} -> güncel ELO / seviye / avatar.
  Future<FaceitPlayer> playerById(String playerId) async =>
      FaceitPlayer.fromJson(await _get('/players/$playerId'));

  /// GET /players/{id}/stats/cs2 -> genel istatistikler.
  /// Hiç CS2 maçı olmayan hesaplar 404 döndürür; bu durumda boş istatistik.
  Future<FaceitLifetimeStats> lifetimeStats(String playerId) async {
    try {
      return FaceitLifetimeStats.fromJson(await _get('/players/$playerId/stats/cs2'));
    } on FaceitException catch (e) {
      if (e.statusCode == 404) return FaceitLifetimeStats.empty;
      rethrow;
    }
  }

  /// GET /players/{id}/history?game=cs2 -> son maçlar.
  ///
  /// History yanıtında harita ve kişisel istatistik yok. Bunları tek istekte
  /// oyuncunun maç istatistikleri uç noktasından alıp birleştiriyoruz; o uç
  /// nokta yanıt vermezse ilk maçlar için tek tek /matches/{id}/stats çağrılır.
  Future<List<FaceitMatch>> recentMatches(String playerId, {int limit = 30}) async {
    final history = await _get(
      '/players/$playerId/history',
      query: {
        'game': 'cs2',
        'offset': '0',
        'limit': '$limit',
        // Verilmezse API yalnızca son 1 ayı döndürür; CS2'nin çıkışından itibaren al.
        'from': '$_cs2ReleaseEpoch',
      },
    );
    var matches = [
      for (final item in asList(history['items']))
        if (asMap(item)?['match_id'] is String)
          FaceitMatch.fromHistory(asMap(item)!, playerId),
    ];
    if (matches.isEmpty) return matches;

    // 1) Toplu oyuncu istatistikleri
    final byId = <String, Map<String, dynamic>>{};
    try {
      final stats = await _get(
        '/players/$playerId/games/cs2/stats',
        query: {'offset': '0', 'limit': '$limit'},
      );
      for (final item in asList(stats['items'])) {
        final s = asMap(asMap(item)?['stats']);
        final id = nonEmpty(s?['Match Id']);
        if (s != null && id != null) byId[id] = s;
      }
    } on FaceitException catch (e) {
      if (e.isAuthError) rethrow;
      // Diğer hatalarda yedek yönteme geçilir.
    }

    if (byId.isNotEmpty) {
      return [
        for (final m in matches) byId[m.matchId] == null ? m : m.withPlayerStats(byId[m.matchId]!),
      ];
    }

    // 2) Yedek: ilk 12 maç için maç bazlı istatistik (paralel)
    final enriched = await Future.wait(matches.take(12).map((m) async {
      try {
        final detail = await matchDetail(m.matchId);
        final row = detail.playerRow(playerId);
        return row == null ? m : m.withPlayerStats(row.raw, mapName: detail.map);
      } catch (_) {
        return m;
      }
    }));
    matches = [...enriched, ...matches.skip(12)];
    return matches;
  }

  /// GET /matches/{id}/stats -> skor tablosu.
  Future<FaceitMatchDetail> matchDetail(String matchId) async =>
      FaceitMatchDetail.fromJson(await _get(
        '/matches/$matchId/stats',
        notFoundMessage: 'Bu maçın istatistikleri henüz hazır değil.',
      ));
}
