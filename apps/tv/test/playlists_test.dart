import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/data/playlist_store.dart';
import 'package:launcher/features/playlists/playlists_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A clock the tests drive, so ordering by "most recently touched" is
  /// checkable rather than a race with the wall clock.
  late DateTime clock;
  DateTime now() => clock;

  late PlaylistStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    clock = DateTime(2026, 8, 21, 12);
    store = PlaylistStore(await SharedPreferences.getInstance(), now: now);
  });

  void tick([int minutes = 1]) => clock = clock.add(Duration(minutes: minutes));

  group('store', () {
    test('a fresh box has no playlists', () {
      expect(store.all, isEmpty);
    });

    test('creates, and puts the newest first', () async {
      await store.create('Перший');
      tick();
      await store.create('Другий');

      expect(store.all.map((p) => p.title), ['Другий', 'Перший']);
      expect(store.all.first.isEmpty, isTrue);
    });

    test('an unnamed playlist still gets a name', () async {
      final playlist = await store.create('   ');

      expect(playlist.title, 'Без назви');
    });

    test('toggles a title in and back out', () async {
      final playlist = await store.create('Дивитись');

      expect(await store.toggle(playlist.id, 'film-1'), isTrue);
      expect(store.byId(playlist.id)?.contains('film-1'), isTrue);

      expect(await store.toggle(playlist.id, 'film-1'), isFalse);
      expect(store.byId(playlist.id)?.contains('film-1'), isFalse);
    });

    test('adds to the front, so the newest addition leads', () async {
      final playlist = await store.create('Список');
      await store.toggle(playlist.id, 'first');
      await store.toggle(playlist.id, 'second');

      expect(store.byId(playlist.id)?.slugs, ['second', 'first']);
    });

    test('a change moves the playlist to the top', () async {
      final older = await store.create('Старий');
      tick();
      await store.create('Новий');
      expect(store.all.first.title, 'Новий');

      tick();
      await store.toggle(older.id, 'film-1');

      expect(store.all.first.title, 'Старий');
    });

    test('renames, and ignores an empty name', () async {
      final playlist = await store.create('Стара назва');

      await store.rename(playlist.id, '  ');
      expect(store.byId(playlist.id)?.title, 'Стара назва');

      await store.rename(playlist.id, 'Нова назва');
      expect(store.byId(playlist.id)?.title, 'Нова назва');
    });

    test('removes just the one', () async {
      final a = await store.create('A');
      tick();
      await store.create('B');

      await store.remove(a.id);

      expect(store.all.map((p) => p.title), ['B']);
    });

    test('says which playlists hold a title', () async {
      final a = await store.create('A');
      tick();
      final b = await store.create('B');
      await store.toggle(a.id, 'film-1');
      await store.toggle(b.id, 'film-2');

      expect(store.holding('film-1').map((p) => p.title), ['A']);
      expect(store.holding('nothing'), isEmpty);
    });

    test('survives a restart', () async {
      final playlist = await store.create('Збережений');
      await store.toggle(playlist.id, 'film-1');

      final reopened = await PlaylistStore.open();

      expect(reopened.all.single.title, 'Збережений');
      expect(reopened.all.single.slugs, ['film-1']);
    });

    test('a row it cannot read is dropped, not fatal', () async {
      SharedPreferences.setMockInitialValues({
        'playlists': [
          'not json',
          '{"id":"pl_1","title":"Ок","slugs":[],"updatedAt":1}',
        ],
      });

      final reopened = await PlaylistStore.open();

      expect(reopened.all.map((p) => p.title), ['Ок']);
    });

    test('notifies listeners so a screen can redraw', () async {
      var notified = 0;
      store.listenable.addListener(() => notified++);

      await store.create('Список');

      expect(notified, 1);
    });
  });

  group('cubit', () {
    PlaylistsCubit cubitWith(FakeTransport transport) => PlaylistsCubit(
      KinostrainApi(transport: transport),
      store,
      PublicPlaylists.unavailable,
    );

    test('resolves slugs to cards in the playlist order', () async {
      final playlist = await store.create('Список');
      await store.toggle(playlist.id, 'a');
      await store.toggle(playlist.id, 'b');
      // Added b last, so it leads.
      final cubit = cubitWith(
        FakeTransport({
          '/content/cards': (_) => listJson(['a', 'b']),
        }),
      );

      await cubit.load();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.mine.single.items.map((c) => c.slug), ['b', 'a']);
    });

    test('drops a title the catalogue no longer carries', () async {
      final playlist = await store.create('Список');
      await store.toggle(playlist.id, 'gone');
      await store.toggle(playlist.id, 'kept');
      final cubit = cubitWith(
        // The batch answers with only one of the two.
        FakeTransport({
          '/content/cards': (_) => listJson(['kept']),
        }),
      );

      await cubit.load();

      expect(cubit.state.mine.single.items.map((c) => c.slug), ['kept']);
    });

    test('asks for every slug on the screen in one batch', () async {
      final a = await store.create('A');
      tick();
      final b = await store.create('B');
      await store.toggle(a.id, 'one');
      await store.toggle(b.id, 'two');
      final transport = FakeTransport({
        '/content/cards': (_) => listJson(['one', 'two']),
      });

      await cubitWith(transport).load();

      expect(
        transport.requests.where((r) => r.url.path.endsWith('/cards')),
        hasLength(1),
        reason: 'a box pays for round trips, and the endpoint takes a list',
      );
    });

    test('an empty playlist costs no request', () async {
      await store.create('Порожній');
      final transport = FakeTransport(const {});

      final cubit = cubitWith(transport);
      await cubit.load();

      expect(transport.requests, isEmpty);
      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.mine.single.items, isEmpty);
    });

    test('public collections are absent until the endpoint exists', () async {
      final cubit = cubitWith(FakeTransport(const {}));

      await cubit.load();

      expect(cubit.state.publicAvailable, isFalse);
      expect(cubit.state.featured, isEmpty);
    });

    test('surfaces a readable failure', () async {
      final playlist = await store.create('Список');
      await store.toggle(playlist.id, 'a');
      final cubit = cubitWith(
        FakeTransport({'/content/cards': (_) => throw const SocketFailure()}),
      );

      await cubit.load();

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.error, isNotNull);
    });

    test('creating through the cubit reloads the screen', () async {
      final cubit = cubitWith(FakeTransport(const {}));
      await cubit.load();
      expect(cubit.state.mine, isEmpty);

      await cubit.create('Новий');

      expect(cubit.state.mine.single.playlist.title, 'Новий');
    });
  });
}
