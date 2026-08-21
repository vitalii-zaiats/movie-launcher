import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/core/home_hero.dart';
import 'package:launcher/core/home_rails.dart';
import 'package:launcher/data/library_store.dart';
import 'package:launcher/data/settings_store.dart';
import 'package:launcher/features/home/home_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeTransport transport;
  late KinostrainApi api;
  late LibraryStore library;
  late SettingsStore settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    transport = FakeTransport(homeRoutes());
    api = KinostrainApi(transport: transport);
    library = await LibraryStore.open();
    settings = await SettingsStore.open();
  });

  test('fills the hero and every API rail in one pass', () async {
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    expect(cubit.state.status.isSuccess, isTrue);
    expect(cubit.state.hero, hasLength(2));
    expect(cubit.state.heroCard?.slug, 'hero-1');
    expect(
      cubit.state.rails.map((rail) => rail.title),
      containsAll(['У тренді', 'Фільми', 'Серіали', 'Аніме']),
    );
  });

  test('asks each catalog rail for its own section', () async {
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    final types = transport.requests
        .where((request) => request.url.path.endsWith('/catalog'))
        .map((request) => request.url.queryParameters['type'])
        .toList();
    expect(types, containsAll(['movie', 'serial', 'anime']));
  });

  test('leaves the local rails out when nothing is stored', () async {
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    expect(cubit.state.resume, isEmpty);
    expect(
      cubit.state.rails.map((rail) => rail.title),
      isNot(contains('Мій список')),
    );
    expect(
      transport.requests.any((r) => r.url.path.endsWith('/content/cards')),
      isFalse,
      reason: 'no stored slugs means no batch lookup to make',
    );
  });

  test('builds Continue watching from stored progress', () async {
    await library.saveProgress(
      WatchProgress(
        slug: 'saved-1',
        position: const Duration(minutes: 30),
        duration: const Duration(minutes: 100),
        updatedAt: DateTime(2026, 8, 20),
      ),
    );
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    expect(cubit.state.resume, hasLength(1));
    expect(cubit.state.resume.single.card.slug, 'saved-1');
    expect(cubit.state.resume.single.progress.fraction, closeTo(0.3, 0.001));
  });

  test('labels a resumed series with the season and episode', () async {
    await library.saveProgress(
      WatchProgress(
        slug: 'saved-1',
        position: const Duration(minutes: 20),
        duration: const Duration(minutes: 50),
        updatedAt: DateTime(2026, 8, 20),
        season: 2,
        episode: 5,
      ),
    );
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    expect(cubit.state.resume.single.label, 'С2 · Е5 · 40%');
  });

  test('labels a resumed film with the percentage alone', () async {
    await library.saveProgress(
      WatchProgress(
        slug: 'saved-1',
        position: const Duration(minutes: 20),
        duration: const Duration(minutes: 50),
        updatedAt: DateTime(2026, 8, 20),
      ),
    );
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    expect(cubit.state.resume.single.label, '40%');
  });

  test('puts Мій список first when something is saved', () async {
    await library.toggleSaved('saved-1');
    final cubit = HomeCubit(api, library, settings);

    await cubit.load();

    expect(cubit.state.rails.first.title, 'Мій список');
    expect(cubit.state.rails.first.items.single.slug, 'saved-1');
  });

  test('a failed batch lookup leaves the API rails alone', () async {
    await library.toggleSaved('saved-1');
    final routes = homeRoutes()..remove('/content/cards');
    final cubit = HomeCubit(
      KinostrainApi(transport: FakeTransport(routes)),
      library,
      settings,
    );

    await cubit.load();

    expect(cubit.state.status.isSuccess, isTrue);
    expect(cubit.state.rails, isNotEmpty);
    expect(
      cubit.state.rails.map((r) => r.title),
      isNot(contains('Мій список')),
    );
  });

  test(
    'surfaces a readable failure when the catalogue is unreachable',
    () async {
      final cubit = HomeCubit(
        KinostrainApi(transport: FakeTransport(const {})),
        library,
        settings,
      );

      await cubit.load();

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.error, isNotNull);
    },
  );

  test('hero selection stays inside the list', () async {
    final cubit = HomeCubit(api, library, settings);
    await cubit.load();

    cubit.showHero(1);
    expect(cubit.state.heroCard?.slug, 'hero-2');

    cubit.showHero(99);
    expect(cubit.state.heroIndex, 1, reason: 'out of range is ignored');
  });

  group('hero carousel', () {
    /// A slider of three, with a dwell short enough to watch in a test.
    Future<HomeCubit> rotating({
      Duration dwell = const Duration(milliseconds: 30),
    }) async {
      final cubit = HomeCubit(
        KinostrainApi(
          transport: FakeTransport({
            ...homeRoutes(),
            '/slider': (_) => listJson(['hero-1', 'hero-2', 'hero-3']),
          }),
        ),
        library,
        settings,
        heroDwell: dwell,
      );
      await cubit.load();
      return cubit;
    }

    Future<void> waitDwells(int count) =>
        Future<void>.delayed(Duration(milliseconds: 30 * count + 25));

    test('moves to the next title on its own', () async {
      final cubit = await rotating();
      expect(cubit.state.heroCard?.slug, 'hero-1');

      await waitDwells(1);

      expect(cubit.state.heroCard?.slug, 'hero-2');
      await cubit.close();
    });

    test('wraps round at the end', () async {
      final cubit = await rotating();

      await waitDwells(3);

      expect(cubit.state.heroCard?.slug, 'hero-1');
      await cubit.close();
    });

    test('holds still while the hero buttons have focus', () async {
      final cubit = await rotating();

      cubit.holdHero(held: true);
      await waitDwells(2);

      expect(
        cubit.state.heroCard?.slug,
        'hero-1',
        reason: 'a title that changes under the thumb opens the wrong film',
      );
      await cubit.close();
    });

    test('starts again once focus leaves', () async {
      final cubit = await rotating();
      cubit.holdHero(held: true);
      await waitDwells(2);

      cubit.holdHero(held: false);
      await waitDwells(1);

      expect(cubit.state.heroCard?.slug, 'hero-2');
      await cubit.close();
    });

    test('a hand-picked slide gets its full dwell', () async {
      final cubit = await rotating();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      cubit.showHero(2);
      // Would already have rotated had the clock not been restarted.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(cubit.state.heroCard?.slug, 'hero-3');
      await cubit.close();
    });

    test('a single slide never rotates', () async {
      final cubit = HomeCubit(
        KinostrainApi(
          transport: FakeTransport({
            ...homeRoutes(),
            '/slider': (_) => listJson(['only-one']),
          }),
        ),
        library,
        settings,
        heroDwell: const Duration(milliseconds: 30),
      );
      await cubit.load();

      await waitDwells(2);

      expect(cubit.state.heroIndex, 0);
      await cubit.close();
    });

    test('closing stops the clock', () async {
      final cubit = await rotating();

      await cubit.close();
      await waitDwells(2);

      // Emitting after close would throw; reaching here means it did not.
      expect(cubit.isClosed, isTrue);
    });
  });

  group('rows switched off in settings', () {
    /// Catalogue sections asked for during this load.
    List<String?> catalogTypes(FakeTransport transport) => transport.requests
        .where((request) => request.url.path.endsWith('/catalog'))
        .map((request) => request.url.queryParameters['type'])
        .toList();

    test('a hidden section is never even requested', () async {
      await settings.toggleRail(HomeRailId.anime.id);
      final cubit = HomeCubit(api, library, settings);

      await cubit.load();

      expect(catalogTypes(transport), isNot(contains('anime')));
      expect(
        cubit.state.rails.map((rail) => rail.title),
        isNot(contains('Аніме')),
      );
      expect(
        cubit.state.rails.map((rail) => rail.title),
        contains('Фільми'),
        reason: 'the rest of the screen is untouched',
      );
    });

    test('hiding У тренді drops its request too', () async {
      await settings.toggleRail(HomeRailId.trending.id);
      final cubit = HomeCubit(api, library, settings);

      await cubit.load();

      expect(
        transport.requests.any((r) => r.url.path.endsWith('/trending')),
        isFalse,
      );
      expect(
        cubit.state.rails.map((rail) => rail.title),
        isNot(contains('У тренді')),
      );
    });

    test('with both local rows off there is no batch lookup', () async {
      await library.saveProgress(
        WatchProgress(
          slug: 'saved-1',
          position: const Duration(minutes: 10),
          duration: const Duration(minutes: 100),
          updatedAt: DateTime(2026, 8, 21),
        ),
      );
      await library.toggleSaved('saved-1');
      await settings.toggleRail(HomeRailId.resume.id);
      await settings.toggleRail(HomeRailId.myList.id);
      final cubit = HomeCubit(api, library, settings);

      await cubit.load();

      expect(cubit.state.resume, isEmpty);
      expect(
        transport.requests.any((r) => r.url.path.endsWith('/content/cards')),
        isFalse,
        reason: 'nothing on screen needs those cards',
      );
    });

    test('turning a row back on reloads without a restart', () async {
      await settings.toggleRail(HomeRailId.anime.id);
      final cubit = HomeCubit(api, library, settings);
      await cubit.load();
      expect(
        cubit.state.rails.map((rail) => rail.title),
        isNot(contains('Аніме')),
      );

      await settings.toggleRail(HomeRailId.anime.id);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(cubit.state.rails.map((rail) => rail.title), contains('Аніме'));
      await cubit.close();
    });

    test('the banner is not fetched when it will not be shown', () async {
      await settings.setHeroMode(HomeHero.clock);
      final cubit = HomeCubit(api, library, settings);

      await cubit.load();

      expect(cubit.state.hero, isEmpty);
      expect(
        transport.requests.any((r) => r.url.path.endsWith('/slider')),
        isFalse,
        reason: 'a banner nobody sees is a round trip worth not making',
      );
      await cubit.close();
    });

    test('switching the banner back on fetches it', () async {
      await settings.setHeroMode(HomeHero.clock);
      final cubit = HomeCubit(api, library, settings);
      await cubit.load();
      expect(cubit.state.hero, isEmpty);

      await settings.setHeroMode(HomeHero.slider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        cubit.state.hero,
        isNotEmpty,
        reason: 'it was never fetched in clock mode, so it has to be now',
      );
      await cubit.close();
    });

    test('a closed cubit stops listening to settings', () async {
      final cubit = HomeCubit(api, library, settings);
      await cubit.load();
      await cubit.close();

      await settings.toggleRail(HomeRailId.anime.id);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Emitting after close would throw; reaching here means it did not.
      expect(cubit.isClosed, isTrue);
    });
  });

  test('tracks what the box is connected by', () async {
    final cubit = HomeCubit(api, library, settings);

    cubit.setLink('none');

    expect(cubit.state.isOffline, isTrue);
  });
}
