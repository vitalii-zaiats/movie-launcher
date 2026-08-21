import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/features/details/details_cubit.dart';

import 'support/fake_api.dart';

void main() {
  /// A series of five seasons whose only filled-in one is [loaded]; asking for
  /// `?season=N` fills in N instead, exactly as the real API does.
  FakeTransport serialTransport({int loaded = 1}) => FakeTransport({
    '/content/show': (query) {
      final asked = int.tryParse(query['season'] ?? '');
      return serialJson(loaded: asked ?? loaded);
    },
  });

  test('opens on the season the API actually filled in', () async {
    // A long-running show whose available season is not season one.
    final cubit = DetailsCubit(
      KinostrainApi(transport: serialTransport(loaded: 4)),
      'show',
      saved: false,
    );

    await cubit.load();

    expect(cubit.state.status.isSuccess, isTrue);
    expect(cubit.state.seasons, hasLength(5));
    expect(cubit.state.season?.number, 4);
    expect(cubit.state.season?.isLoaded, isTrue);
  });

  test('an unfetched season is not an empty one', () async {
    final cubit = DetailsCubit(
      KinostrainApi(transport: serialTransport()),
      'show',
      saved: false,
    );

    await cubit.load();

    final untouched = cubit.state.seasons[3];
    expect(untouched.isLoaded, isFalse);
    expect(untouched.number, 4);
    expect(untouched.episodes, isEmpty);
  });

  test('fetches a season the first time it is looked at', () async {
    final transport = serialTransport();
    final cubit = DetailsCubit(
      KinostrainApi(transport: transport),
      'show',
      saved: false,
    );
    await cubit.load();

    await cubit.showSeason(3);

    expect(transport.requests.last.url.queryParameters['season'], '4');
    expect(cubit.state.seasonIndex, 3);
    expect(cubit.state.season?.number, 4);
    expect(cubit.state.season?.isLoaded, isTrue);
    expect(cubit.state.season?.episodes, hasLength(2));
    expect(cubit.state.seasonLoading, isFalse);
  });

  test('keeps the seasons it has already fetched', () async {
    final transport = serialTransport();
    final cubit = DetailsCubit(
      KinostrainApi(transport: transport),
      'show',
      saved: false,
    );
    await cubit.load();

    await cubit.showSeason(3);
    await cubit.showSeason(0);

    expect(
      cubit.state.seasons[3].isLoaded,
      isTrue,
      reason: 'season four stays filled in after moving away from it',
    );
    expect(cubit.state.seasons[0].isLoaded, isTrue);
  });

  test('does not refetch a season it already has', () async {
    final transport = serialTransport();
    final cubit = DetailsCubit(
      KinostrainApi(transport: transport),
      'show',
      saved: false,
    );
    await cubit.load();
    await cubit.showSeason(3);
    final count = transport.requests.length;

    await cubit.showSeason(3);

    expect(transport.requests, hasLength(count));
    expect(cubit.state.seasonLoading, isFalse);
  });

  test('selecting the already-loaded season costs no request', () async {
    final transport = serialTransport();
    final cubit = DetailsCubit(
      KinostrainApi(transport: transport),
      'show',
      saved: false,
    );
    await cubit.load();
    final count = transport.requests.length;

    await cubit.showSeason(0);

    expect(transport.requests, hasLength(count));
  });

  test('a season that fails to fetch stops loading and says why', () async {
    var first = true;
    final cubit = DetailsCubit(
      KinostrainApi(
        transport: FakeTransport({
          '/content/show': (query) {
            if (first) {
              first = false;
              return serialJson();
            }
            throw const SocketFailure();
          },
        }),
      ),
      'show',
      saved: false,
    );
    await cubit.load();

    await cubit.showSeason(2);

    expect(cubit.state.seasonLoading, isFalse);
    expect(cubit.state.error, isNotNull);
    expect(cubit.state.seasons[2].isLoaded, isFalse);
  });

  test('ignores a season that arrives after the user moved on', () async {
    final transport = serialTransport();
    final cubit = DetailsCubit(
      KinostrainApi(transport: transport),
      'show',
      saved: false,
    );
    await cubit.load();

    // Two chips in quick succession; only the second one's result should land.
    final first = cubit.showSeason(1);
    final second = cubit.showSeason(4);
    await Future.wait([first, second]);

    expect(cubit.state.seasonIndex, 4);
    expect(cubit.state.season?.number, 5);
    expect(cubit.state.season?.isLoaded, isTrue);
  });

  test('an out-of-range season is ignored', () async {
    final cubit = DetailsCubit(
      KinostrainApi(transport: serialTransport()),
      'show',
      saved: false,
    );
    await cubit.load();

    await cubit.showSeason(99);

    expect(cubit.state.seasonIndex, 0);
  });
}
