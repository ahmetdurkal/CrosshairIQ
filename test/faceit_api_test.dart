// FaceitApi'nin HTTP katmanı: doğru URL, Authorization başlığı, hata eşlemesi
// ve maç geçmişi + oyuncu istatistiklerinin birleştirilmesi.
import 'dart:convert';

import 'package:crosshair_iq/services/faceit_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  test('Nickname araması: URL ve Bearer başlığı', () async {
    late http.Request captured;
    final api = FaceitApi('secret-key', client: MockClient((req) async {
      captured = req;
      return _json({
        'player_id': 'p1',
        'nickname': 'Tester',
        'games': {
          'cs2': {'skill_level': 5, 'faceit_elo': 1200},
        },
      });
    }));

    final p = await api.playerByNickname('Tester');
    expect(captured.url.toString(), 'https://open.faceit.com/data/v4/players?nickname=Tester');
    expect(captured.headers['Authorization'], 'Bearer secret-key');
    expect(p.playerId, 'p1');
    expect(p.elo, 1200);
  });

  test('Hata kodları Türkçe mesaja çevrilir', () async {
    Future<FaceitException> errFor(int code) async {
      final api = FaceitApi('k', client: MockClient((_) async => _json({'errors': []}, code)));
      try {
        await api.playerByNickname('x');
        fail('hata bekleniyordu');
      } on FaceitException catch (e) {
        return e;
      }
    }

    expect((await errFor(401)).isAuthError, isTrue);
    expect((await errFor(403)).isAuthError, isTrue);
    expect((await errFor(404)).message, contains('bulunamadı'));
    expect((await errFor(429)).message, contains('Çok fazla istek'));
  });

  test('Ağ hatası anlaşılır mesaj verir', () async {
    final api = FaceitApi('k', client: MockClient((_) async => throw http.ClientException('offline')));
    expect(
      () => api.playerById('p1'),
      throwsA(isA<FaceitException>().having((e) => e.message, 'message', contains('bağlanılamadı'))),
    );
  });

  test('CS2 istatistiği olmayan hesap boş istatistik döner', () async {
    final api = FaceitApi('k', client: MockClient((_) async => _json({}, 404)));
    final s = await api.lifetimeStats('p1');
    expect(s.matches, 0);
  });

  test('Maç geçmişi + oyuncu istatistikleri birleştirilir', () async {
    final paths = <String>[];
    final api = FaceitApi('k', client: MockClient((req) async {
      paths.add(req.url.path);
      if (req.url.path.endsWith('/history')) {
        expect(req.url.queryParameters['game'], 'cs2');
        expect(req.url.queryParameters['limit'], '30');
        return _json({
          'items': [
            {
              'match_id': 'm1',
              'finished_at': 1765000000,
              'teams': {
                'faction1': {
                  'players': [
                    {'player_id': 'p1'},
                  ],
                },
                'faction2': {'players': []},
              },
              'results': {
                'winner': 'faction1',
                'score': {'faction1': 13, 'faction2': 7},
              },
            },
          ],
        });
      }
      if (req.url.path.endsWith('/games/cs2/stats')) {
        return _json({
          'items': [
            {
              'stats': {
                'Match Id': 'm1',
                'Map': 'de_nuke',
                'Kills': '25',
                'Deaths': '10',
                'Assists': '5',
                'Headshots %': '60',
                'K/D Ratio': '2.5',
              },
            },
          ],
        });
      }
      return _json({}, 404);
    }));

    final list = await api.recentMatches('p1');
    expect(paths, ['/data/v4/players/p1/history', '/data/v4/players/p1/games/cs2/stats']);
    final m = list.single;
    expect(m.map, 'Nuke');
    expect(m.won, isTrue);
    expect(m.scoreText, '13 : 7');
    expect(m.kills, 25);
    expect(m.hsPercent, 60);
  });

  test('Toplu istatistik yoksa maç bazlı istatistiğe düşer', () async {
    final api = FaceitApi('k', client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/history')) {
        return _json({
          'items': [
            {
              'match_id': 'm9',
              'finished_at': 1765000000,
              'teams': {},
              'results': {},
            },
          ],
        });
      }
      if (path.endsWith('/matches/m9/stats')) {
        return _json({
          'rounds': [
            {
              'round_stats': {'Map': 'de_ancient'},
              'teams': [
                {
                  'team_stats': {'Team': 't', 'Final Score': '13', 'Team Win': '1'},
                  'players': [
                    {
                      'player_id': 'p1',
                      'nickname': 'me',
                      'player_stats': {'Kills': '17', 'Deaths': '9', 'Result': '1', 'Score': '13 / 11'},
                    },
                  ],
                },
              ],
            },
          ],
        });
      }
      return _json({}, 500);
    }));

    final m = (await api.recentMatches('p1')).single;
    expect(m.map, 'Ancient');
    expect(m.kills, 17);
    expect(m.won, isTrue);
    expect(m.scoreText, '13 : 11');
  });
}
