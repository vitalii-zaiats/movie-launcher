import 'package:ashdi_finder/ashdi_finder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/data/stream_resolver.dart';
import 'package:launcher/features/player/player_cubit.dart';

import 'support/fake_api.dart';

Season season(
  Map<String, dynamic> playerData, {
  int number = 1,
  List<String>? players,
  bool rightsBlocked = false,
}) => Season.fromJson({
  'id': number,
  'number': number,
  'description': '',
  'shortDescription': '',
  'frames': <Object>[],
  'playerData': playerData,
  'players': players ?? ['ashdi'],
  'rightsBlocked': rightsBlocked,
  'readyEpisodesCount': 0,
  'episodes': null,
});

String playerPage(String url) =>
    "<script>player = new Playerjs({id:'v', file:'$url'});</script>";

/// Two voice-overs on one film, the shape the catalogue normally returns.
Season twoDubs() => season({
  'ashdi': [
    {'name': 'Le-Doyen', 'link': 'https://ashdi.vip/vod/1'},
    {'name': 'DniproFilm', 'link': 'https://ashdi.vip/vod/2'},
  ],
});

void main() {
  StreamResolver resolverFor(Future<String> Function(Uri url) fetch) =>
      StreamResolver(
        ashdi: AshdiResolver(fetch: (url, {referer}) => fetch(url)),
      );

  /// A client whose `?season=N` fills in season N, as the real API does.
  KinostrainApi apiFor(FakeTransport transport) =>
      KinostrainApi(transport: transport);

  FakeTransport serialTransport() => FakeTransport({
    '/content/show': (query) =>
        serialJson(loaded: int.tryParse(query['season'] ?? '') ?? 1),
  });

  PlayerCubit cubitFor(
    Future<String> Function(Uri url) fetch, {
    FakeTransport? transport,
  }) => PlayerCubit(
    resolverFor(fetch),
    apiFor(transport ?? serialTransport()),
    'show',
  );

  group('films', () {
    test('lists every dub and plays the first that answers', () async {
      final cubit = cubitFor(
        (url) async => playerPage('https://a.test/x/index.m3u8'),
      );

      await cubit.start(seasons: [twoDubs()], seasonNumber: 1);

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.dubs.map((d) => d.label), ['Le-Doyen', 'DniproFilm']);
      expect(cubit.state.selected, 0);
      expect(cubit.state.stream?.dub, 'Le-Doyen');
      expect(cubit.state.canSwitchDub, isTrue);
      expect(cubit.state.canSwitchSeason, isFalse);
    });

    test('skips a dub that does not answer, without failing', () async {
      final cubit = cubitFor((url) async {
        if (url.toString().endsWith('/1')) throw const AshdiException('down');
        return playerPage('https://a.test/second/index.m3u8');
      });

      await cubit.start(seasons: [twoDubs()], seasonNumber: 1);

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.selected, 1);
      expect(cubit.state.stream?.dub, 'DniproFilm');
    });

    test('switches to the dub that was picked', () async {
      final cubit = cubitFor(
        (url) async =>
            playerPage('https://a.test/${url.pathSegments.last}/index.m3u8'),
      );
      await cubit.start(seasons: [twoDubs()], seasonNumber: 1);
      expect(cubit.state.stream?.url, 'https://a.test/1/index.m3u8');

      await cubit.selectDub(1);

      expect(cubit.state.selected, 1);
      expect(cubit.state.stream?.url, 'https://a.test/2/index.m3u8');
    });

    test('a dub that fails to open leaves the current one playing', () async {
      final cubit = cubitFor((url) async {
        if (url.toString().endsWith('/2')) return '<html>nothing</html>';
        return playerPage('https://a.test/first/index.m3u8');
      });
      await cubit.start(seasons: [twoDubs()], seasonNumber: 1);

      await cubit.selectDub(1);

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.stream?.url, 'https://a.test/first/index.m3u8');
      expect(cubit.state.error, 'Ця озвучка недоступна');
    });

    test('rights-blocked says so rather than searching', () async {
      var opened = 0;
      final cubit = cubitFor((url) async {
        opened++;
        return playerPage('https://a.test/x/index.m3u8');
      });

      await cubit.start(
        seasons: [
          season({
            'ashdi': [
              {'name': 'X', 'link': 'https://ashdi.vip/vod/1'},
            ],
          }, rightsBlocked: true),
        ],
        seasonNumber: 1,
      );

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.error, 'Недоступно через права');
      expect(opened, 0);
    });

    test('says the network was the problem when it was', () async {
      final cubit = cubitFor(
        (url) async => throw const AshdiException(
          'could not open the player page',
          cause: 'SocketException',
        ),
      );

      await cubit.start(seasons: [twoDubs()], seasonNumber: 1);

      expect(cubit.state.error, contains('не вдалося зʼєднатися з ashdi.vip'));
    });

    test('says so when the page loaded but held no stream', () async {
      final cubit = cubitFor((url) async => '<html>no player</html>');

      await cubit.start(seasons: [twoDubs()], seasonNumber: 1);

      expect(cubit.state.error, contains('сторінка плеєра без потоку'));
    });
  });

  group('series', () {
    /// Season 1 filled in with two episodes; season 2 a bare number.
    List<Season> sparseSeries() => [
      season({
        '1': {
          'ashdi': [
            {'name': 'Дубляж', 'link': 'https://ashdi.vip/vod/s1e1'},
          ],
        },
        '2': {
          'ashdi': [
            {'name': 'Дубляж', 'link': 'https://ashdi.vip/vod/s1e2'},
          ],
        },
      }),
      Season.fromJson({
        'id': 2,
        'number': 2,
        'description': '',
        'shortDescription': '',
        'frames': <Object>[],
        'playerData': <String, Object>{},
        'players': null,
        'rightsBlocked': false,
        'readyEpisodesCount': 0,
        'episodes': null,
      }),
    ];

    test('plays the episode it was opened on', () async {
      final cubit = cubitFor(
        (url) async =>
            playerPage('https://a.test/${url.pathSegments.last}/index.m3u8'),
      );

      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 2);

      expect(cubit.state.episode, 2);
      expect(cubit.state.stream?.url, contains('s1e2'));
      expect(cubit.state.canSwitchSeason, isTrue);
    });

    test('switches episode without leaving the player', () async {
      final cubit = cubitFor(
        (url) async =>
            playerPage('https://a.test/${url.pathSegments.last}/index.m3u8'),
      );
      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 1);

      await cubit.selectEpisode(2);

      expect(cubit.state.episode, 2);
      expect(cubit.state.stream?.url, contains('s1e2'));
      expect(cubit.state.status.isSuccess, isTrue);
    });

    test('lists the episodes of the current season', () async {
      final cubit = cubitFor(
        (url) async => playerPage('https://a.test/x/index.m3u8'),
      );

      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 1);

      expect(cubit.state.episodes.map((e) => e.number), [1, 2]);
    });

    test('fetches an unloaded season and lands on its first episode', () async {
      final transport = serialTransport();
      final cubit = cubitFor(
        (url) async => playerPage('https://a.test/x/index.m3u8'),
        transport: transport,
      );
      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 1);

      await cubit.selectSeason(2);

      expect(transport.requests.last.url.queryParameters['season'], '2');
      expect(cubit.state.seasonNumber, 2);
      expect(cubit.state.season?.isLoaded, isTrue);
      expect(cubit.state.episode, 1, reason: 'lands on the first episode');
      expect(cubit.state.seasonLoading, isFalse);
      expect(cubit.state.status.isSuccess, isTrue);
    });

    test('does not refetch a season it already has', () async {
      final transport = serialTransport();
      final cubit = cubitFor(
        (url) async => playerPage('https://a.test/x/index.m3u8'),
        transport: transport,
      );
      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 1);
      await cubit.selectSeason(2);
      final count = transport.requests.length;

      await cubit.selectSeason(1);
      await cubit.selectSeason(2);

      expect(transport.requests, hasLength(count));
    });

    test('a season that fails to fetch reports it', () async {
      final cubit = cubitFor(
        (url) async => playerPage('https://a.test/x/index.m3u8'),
        transport: FakeTransport({
          '/content/show': (_) => throw const SocketFailure(),
        }),
      );
      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 1);

      await cubit.selectSeason(2);

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.seasonLoading, isFalse);
    });

    test('picking the season already playing changes nothing', () async {
      final transport = serialTransport();
      final cubit = cubitFor(
        (url) async => playerPage('https://a.test/x/index.m3u8'),
        transport: transport,
      );
      await cubit.start(seasons: sparseSeries(), seasonNumber: 1, episode: 1);
      final count = transport.requests.length;

      await cubit.selectSeason(1);

      expect(transport.requests, hasLength(count));
    });
  });
}
