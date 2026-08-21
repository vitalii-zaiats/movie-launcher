import 'package:flutter_test/flutter_test.dart';
import 'package:iptv/iptv.dart';
import 'package:launcher/data/iptv_store.dart';
import 'package:launcher/data/sweet_tv_store.dart';
import 'package:launcher/features/tv/live_channel.dart';
import 'package:launcher/features/tv/tv_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sweet.dart';

/// A playlist with two groups, written the way a real list is.
String listOf(List<(String name, String group, String url)> channels) => [
  '#EXTM3U',
  for (final (name, group, url) in channels) ...[
    '#EXTINF:-1 group-title="$group",$name',
    url,
  ],
].join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IptvStore store;
  late SweetTvStore sweetStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await IptvStore.open();
    sweetStore = await SweetTvStore.open();
    // Most of these tests are about playlists; the sweet.tv source is switched
    // on per test where it is the subject.
    await sweetStore.setEnabled(false);
  });

  IptvLoader loaderOf(Map<String, String> bySourceUrl) => IptvLoader(
    fetch: (url) async {
      final body = bySourceUrl[url.toString()];
      if (body == null) throw IptvException('нема', url: url);
      return body;
    },
  );

  IptvLoader oneList(String body) =>
      loaderOf({IptvSource.freeTvUkraine.url: body});

  group('store', () {
    test('starts with the built-in source and nothing starred', () {
      expect(store.sources(), [IptvSource.freeTvUkraine]);
      expect(store.favourites, isEmpty);
      expect(store.lastChannelId, isNull);
    });

    test('stars by id, because names differ between lists', () async {
      expect(await store.toggleFavourite('https://x.test/a.m3u8'), isTrue);
      expect(store.isFavourite('https://x.test/a.m3u8'), isTrue);

      expect(await store.toggleFavourite('https://x.test/a.m3u8'), isFalse);
      expect(store.isFavourite('https://x.test/a.m3u8'), isFalse);
    });

    test('remembers where the viewer left off', () async {
      await store.rememberChannel('https://x.test/a.m3u8');

      final reopened = await IptvStore.open();
      expect(reopened.lastChannelId, 'https://x.test/a.m3u8');
    });

    test('an added source joins the built-in one', () async {
      await store.addSource('https://x.test/mine.m3u8');

      expect(store.sources(), hasLength(2));
      expect(store.sources().last.title, 'mine.m3u8');
    });

    test('the same source is not added twice', () async {
      await store.addSource('https://x.test/mine.m3u8');
      await store.addSource('https://x.test/mine.m3u8');

      expect(store.sources(), hasLength(2));
    });

    test(
      'clear takes the stars, the source list and the last channel',
      () async {
        await store.toggleFavourite('https://x.test/a.m3u8');
        await store.addSource('https://x.test/mine.m3u8');
        await store.rememberChannel('https://x.test/a.m3u8');

        await store.clear();

        expect(store.favourites, isEmpty);
        expect(store.sources(), [IptvSource.freeTvUkraine]);
        expect(store.lastChannelId, isNull);
      },
    );
  });

  group('loading', () {
    test('reads the channels and their groups', () async {
      final cubit = TvCubit(
        oneList(
          listOf([
            ('Перший', 'Новини', 'https://x.test/1.m3u8'),
            ('Спорт 1', 'Спорт', 'https://x.test/2.m3u8'),
          ]),
        ),
        store,
        emptySweet(),
        sweetStore,
      );

      await cubit.load();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.channels, hasLength(2));
      // Starred first, then the playlist's own groups in order.
      expect(cubit.state.groups, [TvState.favourites, 'Новини', 'Спорт']);
    });

    test('opens on everything, not on an empty favourites group', () async {
      final cubit = TvCubit(
        oneList(listOf([('A', 'Новини', 'https://x.test/1.m3u8')])),
        store,
        emptySweet(),
        sweetStore,
      );

      await cubit.load();

      expect(cubit.state.group, isNull);
      expect(cubit.state.visible(store.favourites), hasLength(1));
    });

    test('merges several lists and keeps the first of a duplicate', () async {
      await store.addSource('https://x.test/second.m3u8');
      final cubit = TvCubit(
        loaderOf({
          IptvSource.freeTvUkraine.url: listOf([
            ('Перший', 'A', 'https://x.test/same.m3u8'),
          ]),
          'https://x.test/second.m3u8': listOf([
            ('Перший (дубль)', 'B', 'https://x.test/same.m3u8'),
            ('Інший', 'B', 'https://x.test/other.m3u8'),
          ]),
        }),
        store,
        emptySweet(),
        sweetStore,
      );

      await cubit.load();

      expect(cubit.state.channels, hasLength(2));
      expect(cubit.state.channels.first.name, 'Перший');
    });

    test('one dead list does not cost the other', () async {
      await store.addSource('https://x.test/dead.m3u8');
      final cubit = TvCubit(
        oneList(listOf([('Живий', 'A', 'https://x.test/1.m3u8')])),
        store,
        emptySweet(),
        sweetStore,
      );

      await cubit.load();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.channels, hasLength(1));
    });

    test('every list failing is a failure', () async {
      final cubit = TvCubit(
        loaderOf(const {}),
        store,
        emptySweet(),
        sweetStore,
      );

      await cubit.load();

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.error, isNotNull);
    });
  });

  group('filtering', () {
    Future<TvCubit> threeChannels() async {
      final cubit = TvCubit(
        oneList(
          listOf([
            ('A', 'Новини', 'https://x.test/1.m3u8'),
            ('B', 'Спорт', 'https://x.test/2.m3u8'),
            ('C', 'Новини', 'https://x.test/3.m3u8'),
          ]),
        ),
        store,
        emptySweet(),
        sweetStore,
      );
      await cubit.load();
      return cubit;
    }

    test('a group shows only its own', () async {
      final cubit = await threeChannels();

      cubit.showGroup('Новини');

      expect(cubit.state.visible(store.favourites).map((c) => c.name), [
        'A',
        'C',
      ]);
    });

    test('favourites is a filter, not a group in the playlist', () async {
      final cubit = await threeChannels();
      await store.toggleFavourite('https://x.test/2.m3u8');

      cubit.showGroup(TvState.favourites);

      expect(cubit.state.visible(store.favourites).map((c) => c.name), ['B']);
    });
  });

  group('sweet.tv alongside the playlists', () {
    /// Two free channels in two categories, and one playlist entry.
    FakeSweet twoChannels() => FakeSweet(
      channels: const [
        (3554, 'Originals HD', 'Вгадай мелодію', [29, 1000]),
        (75, 'Один за всіх', null, [30, 1000]),
      ],
      categories: const [
        (1000, 'Всi', 1),
        (29, 'Розважальні', 9),
        (30, 'Серіальні', 8),
      ],
    );

    Future<TvCubit> both(FakeSweet sweet) async {
      await sweetStore.setEnabled(true);
      final cubit = TvCubit(
        oneList(listOf([('Перший', 'Новини', 'https://x.test/1.m3u8')])),
        store,
        sweet.client,
        sweetStore,
      );
      await cubit.load();
      return cubit;
    }

    test('both sources land in one list, sweet.tv first', () async {
      final cubit = await both(twoChannels());

      expect(cubit.state.channels.map((c) => c.name), [
        'Originals HD',
        'Один за всіх',
        'Перший',
      ]);
    });

    test('a sweet channel is grouped by its first real category', () async {
      final cubit = await both(twoChannels());

      expect(cubit.state.channels.first.group, 'Розважальні');
      expect(
        cubit.state.groups,
        isNot(contains('Всi')),
        reason: 'the catch-all is not a chip — every channel is in it',
      );
    });

    test('carries what is on now, straight off the list', () async {
      final cubit = await both(twoChannels());

      expect(cubit.state.channels.first.nowPlaying, 'Вгадай мелодію');
      expect(cubit.state.channels.last.nowPlaying, isNull);
    });

    test('ids never collide with a playlist URL', () async {
      final cubit = await both(twoChannels());

      expect(cubit.state.channels.first.id, 'sweet:3554');
      expect(cubit.state.channels.last.id, 'https://x.test/1.m3u8');
    });

    test('switched off, it is a request never made', () async {
      final sweet = twoChannels();
      await sweetStore.setEnabled(false);
      final cubit = TvCubit(
        oneList(listOf([('Перший', 'Новини', 'https://x.test/1.m3u8')])),
        store,
        sweet.client,
        sweetStore,
      );

      await cubit.load();

      expect(sweet.asked, isEmpty);
      expect(cubit.state.channels, hasLength(1));
    });

    test('a dead sweet.tv does not cost the playlists', () async {
      final cubit = await both(FakeSweet(fail: true));

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.channels.single.name, 'Перший');
    });

    test('a playlist URL is played as it stands', () async {
      final cubit = await both(twoChannels());
      final playlist = cubit.state.channels.last;

      expect(await cubit.streamUrl(playlist), 'https://x.test/1.m3u8');
    });

    test('a sweet channel is traded for a lease on every open', () async {
      final sweet = twoChannels();
      final cubit = await both(sweet);
      final channel = cubit.state.channels.first;

      expect(
        await cubit.streamUrl(channel),
        'http://stitch.test/main.m3u8?c=1',
        reason: 'https there is a certificate chain Android refuses',
      );
      await cubit.streamUrl(channel);

      expect(
        sweet.asked.where((r) => r.url.path.endsWith('OpenStream.json')),
        hasLength(2),
        reason: 'the URL expires, so it is asked for again rather than kept',
      );
    });

    test('only sweet channels have a guide to ask for', () async {
      final start = DateTime(2026, 8, 21, 12).millisecondsSinceEpoch ~/ 1000;
      final sweet = FakeSweet(
        channels: const [
          (3554, 'Originals HD', null, [29]),
        ],
        categories: const [(29, 'Розважальні', 9)],
        programmes: [
          ('Зараз', start, start + 1800),
          ('Далі', start + 1800, start + 3600),
        ],
      );
      final cubit = await both(sweet);

      final schedule = await cubit.scheduleFor(cubit.state.channels.first);
      expect(schedule, isNotNull);
      final moment = DateTime.fromMillisecondsSinceEpoch((start + 600) * 1000);
      expect(schedule!.onAt(moment)?.title, 'Зараз');
      expect(schedule.afterAt(moment)?.title, 'Далі');

      expect(
        await cubit.scheduleFor(cubit.state.channels.last),
        isNull,
        reason: 'a playlist has no programme guide to ask for',
      );
    });

    test('a guide that fails to load is not an error on screen', () async {
      final sweet = FakeSweet(
        channels: const [
          (3554, 'Originals HD', null, [29]),
        ],
        categories: const [(29, 'Розважальні', 9)],
      );
      final cubit = await both(sweet);

      // No programmes canned: the schedule request 404s.
      final live = cubit.state.channels.first;
      await expectLater(cubit.scheduleFor(live), completes);
    });
  });

  group('switching channel', () {
    Future<TvCubit> loaded() async {
      final cubit = TvCubit(
        oneList(
          listOf([
            ('A', 'G', 'https://x.test/1.m3u8'),
            ('B', 'G', 'https://x.test/2.m3u8'),
            ('C', 'G', 'https://x.test/3.m3u8'),
          ]),
        ),
        store,
        emptySweet(),
        sweetStore,
      );
      await cubit.load();
      return cubit;
    }

    test('goes forward and back', () async {
      final cubit = await loaded();
      final first = cubit.state.channels.first;

      expect(cubit.next(first, step: 1)?.name, 'B');
      expect(cubit.next(first, step: -1)?.name, 'C', reason: 'wraps round');
    });

    test('stays inside the group that is showing', () async {
      final cubit = TvCubit(
        oneList(
          listOf([
            ('A', 'Новини', 'https://x.test/1.m3u8'),
            ('B', 'Спорт', 'https://x.test/2.m3u8'),
            ('C', 'Новини', 'https://x.test/3.m3u8'),
          ]),
        ),
        store,
        emptySweet(),
        sweetStore,
      );
      await cubit.load();
      cubit.showGroup('Новини');

      final a = cubit.state.channels.first;
      expect(
        cubit.next(a, step: 1)?.name,
        'C',
        reason: 'skips the other group',
      );
    });

    test('a channel no longer on screen falls back to the first', () async {
      final cubit = await loaded();
      cubit.showGroup(TvState.favourites); // nothing starred

      const stranger = PlaylistChannel(
        IptvChannel(name: 'X', url: 'https://x.test/gone.m3u8'),
      );
      expect(cubit.next(stranger, step: 1), isNull);
    });
  });
}
