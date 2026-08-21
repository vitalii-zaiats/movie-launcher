import 'dart:convert';

import 'package:ashdi_finder/ashdi_finder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/data/stream_resolver.dart';

/// Builds a season straight from the API's own JSON shape.
Season season(Map<String, dynamic> playerData, {List<String>? players}) =>
    Season.fromJson({
      'id': 1,
      'number': 1,
      'description': '',
      'shortDescription': '',
      'frames': <Object>[],
      'playerData': playerData,
      'players': players ?? ['ashdi', 'vidsrc'],
      'rightsBlocked': false,
      'readyEpisodesCount': 0,
      'episodes': null,
    });

/// A player page carrying one stream.
String playerPage(String url) =>
    "<script>player = new Playerjs({id:'v', file:'$url'});</script>";

void main() {
  test('resolves the m3u8 behind an ashdi link', () async {
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        fetch: (url, {referer}) async =>
            playerPage('https://a.test/one/index.m3u8'),
      ),
    );

    final stream = await resolver.resolve(
      season({
        'ashdi': [
          {'name': 'DniproFilm', 'link': 'https://ashdi.vip/vod/1'},
        ],
      }),
    );

    expect(stream?.url, 'https://a.test/one/index.m3u8');
    expect(stream?.provider, 'ashdi');
    expect(stream?.dub, 'DniproFilm');
    expect(stream?.embedUrl, 'https://ashdi.vip/vod/1');
  });

  test('skips a provider whose player it does not understand', () async {
    var opened = 0;
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        fetch: (url, {referer}) async {
          opened++;
          return playerPage('https://a.test/x/index.m3u8');
        },
      ),
    );

    final stream = await resolver.resolve(
      season({
        'vidsrc': [
          {
            'name': 'Оригінал',
            'link': 'https://vsembed.su/embed/movie?imdb=tt1',
          },
        ],
      }),
    );

    expect(stream, isNull);
    expect(opened, 0, reason: 'a non-ashdi embed is a different page');
  });

  test('falls through to the next dub when one is unreachable', () async {
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        fetch: (url, {referer}) async {
          if (url.toString().endsWith('/1')) {
            throw const AshdiException('down');
          }
          return playerPage('https://a.test/second/index.m3u8');
        },
      ),
    );

    final stream = await resolver.resolve(
      season({
        'ashdi': [
          {'name': 'Перший', 'link': 'https://ashdi.vip/vod/1'},
          {'name': 'Другий', 'link': 'https://ashdi.vip/vod/2'},
        ],
      }),
    );

    expect(stream?.url, 'https://a.test/second/index.m3u8');
    expect(stream?.dub, 'Другий');
  });

  test('a page that holds no stream is not a stream', () async {
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        fetch: (url, {referer}) async => '<html>nothing here</html>',
      ),
    );

    final stream = await resolver.resolve(
      season({
        'ashdi': [
          {'name': 'X', 'link': 'https://ashdi.vip/vod/1'},
        ],
      }),
    );

    expect(stream, isNull);
  });

  test('asks for the episode the caller named', () async {
    final opened = <String>[];
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        fetch: (url, {referer}) async {
          opened.add(url.toString());
          return playerPage('https://a.test/ep/index.m3u8');
        },
      ),
    );

    // A series keys its players by episode number.
    final serial = season({
      '1': {
        'ashdi': [
          {'name': 'Дубляж', 'link': 'https://ashdi.vip/vod/ep1'},
        ],
      },
      '2': {
        'ashdi': [
          {'name': 'Дубляж', 'link': 'https://ashdi.vip/vod/ep2'},
        ],
      },
    });

    await resolver.resolve(serial, episode: 2);

    expect(opened, ['https://ashdi.vip/vod/ep2']);
  });

  test('sends the referer the embed page checks for', () async {
    String? seen;
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        referer: 'https://kinostrain.com/',
        fetch: (url, {referer}) async {
          seen = referer;
          return playerPage('https://a.test/x/index.m3u8');
        },
      ),
    );

    await resolver.resolve(
      season({
        'ashdi': [
          {'name': 'X', 'link': 'https://ashdi.vip/vod/1'},
        ],
      }),
    );

    expect(seen, 'https://kinostrain.com/');
  });

  test('a serial playlist page resolves to the asked-for leaf', () async {
    final playlist = jsonEncode([
      {
        'title': 'Сезон 1',
        'folder': [
          {'title': 'Серія 1', 'file': 'https://a.test/s01e01/index.m3u8'},
          {'title': 'Серія 2', 'file': 'https://a.test/s01e02/index.m3u8'},
        ],
      },
    ]);
    final resolver = StreamResolver(
      ashdi: AshdiResolver(
        fetch: (url, {referer}) async =>
            "<script>player = new Playerjs({id:'v', file:'$playlist'});</script>",
      ),
    );

    // A film-shaped season pointing at a /serial/ page: the leaf is chosen by
    // the season and episode the caller passed.
    final stream = await resolver.resolve(
      season({
        'ashdi': [
          {'name': 'Дубляж', 'link': 'https://ashdi.vip/serial/1'},
        ],
      }),
      episode: 2,
    );

    expect(stream?.url, 'https://a.test/s01e02/index.m3u8');
  });
}
