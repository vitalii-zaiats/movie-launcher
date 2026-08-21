import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:mobile/features/catalog/cubit/catalog_cubit.dart';

import 'support/fake_api.dart';

void main() {
  late FakeTransport transport;
  late KinostrainApi api;

  setUp(() {
    transport = FakeTransport(defaultRoutes());
    api = KinostrainApi(transport: transport);
  });

  /// Lets the fire-and-forget filters request settle.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('start', () {
    test('loads the first page and the filter vocabulary', () async {
      final cubit = CatalogCubit(api);

      await cubit.start();
      await settle();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, hasLength(4));
      expect(cubit.state.meta?.page, 1);
      expect(cubit.state.canLoadMore, isTrue);
      expect(cubit.state.sectionFilters?.allGenres, hasLength(2));
    });

    test('defaults to the movie section', () async {
      final cubit = CatalogCubit(api);

      await cubit.start();

      expect(cubit.state.type, ContentType.movie);
      // start() also fires the filters request, which carries no `type`.
      final catalogRequest = transport.requests.firstWhere(
        (request) => request.url.path.endsWith('/catalog'),
      );
      expect(catalogRequest.url.queryParameters['type'], 'movie');
    });

    test('still shows the grid when the filter request fails', () async {
      final routes = defaultRoutes()..remove('/catalog/filters');
      final cubit = CatalogCubit(
        KinostrainApi(transport: FakeTransport(routes)),
      );

      await cubit.start();
      await settle();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, isNotEmpty);
      expect(cubit.state.filters, isNull);
    });
  });

  group('pagination', () {
    test('appends the next page instead of replacing it', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();

      await cubit.loadMore();

      expect(cubit.state.items, hasLength(8));
      expect(cubit.state.items.first.slug, 'movie-1');
      expect(cubit.state.items.last.slug, 'movie-8');
      expect(cubit.state.meta?.page, 2);
      expect(cubit.state.isLoadingMore, isFalse);
    });

    test('stops asking once the last page is in', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();

      await cubit.loadMore();
      await cubit.loadMore();
      final requestCount = transport.requests.length;
      await cubit.loadMore();

      expect(cubit.state.canLoadMore, isFalse);
      expect(cubit.state.items, hasLength(12));
      expect(
        transport.requests,
        hasLength(requestCount),
        reason: 'no request past the last page',
      );
    });

    test('ignores re-entry while a page is already in flight', () async {
      transport.latency = const Duration(milliseconds: 30);
      final cubit = CatalogCubit(api);
      await cubit.start();
      final before = transport.requests.length;

      // What a scroll listener does when several frames fire in a row.
      final first = cubit.loadMore();
      final second = cubit.loadMore();
      await Future.wait([first, second]);

      expect(transport.requests.length - before, 1);
      expect(cubit.state.items, hasLength(8));
    });

    test('keeps the loaded items when the next page fails', () async {
      var call = 0;
      final cubit = CatalogCubit(
        KinostrainApi(
          transport: FakeTransport({
            '/catalog': (query) {
              call++;
              if (call > 1) throw const SocketFailure();
              return catalogJson(page: 1, totalPages: 3);
            },
          }),
        ),
      );
      await cubit.start();

      await cubit.loadMore();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, hasLength(4));
      expect(cubit.state.isLoadingMore, isFalse);
      expect(cubit.state.canLoadMore, isTrue, reason: 'retry stays available');
    });
  });

  group('filters', () {
    test('sends the selected genre and year as slugs', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();

      await cubit.setGenre('bojovik');
      await cubit.setYear('2006-2010');

      final query = transport.requests.last.url.queryParameters;
      expect(query['genres'], 'bojovik');
      expect(query['year'], '2006-2010');
      expect(cubit.state.hasActiveFilters, isTrue);
    });

    test('drops genre and year when the section changes', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();
      await cubit.setGenre('bojovik');

      await cubit.changeType(ContentType.anime);

      expect(cubit.state.type, ContentType.anime);
      expect(cubit.state.genreSlug, isNull);
      expect(cubit.state.yearSlug, isNull);
      final query = transport.requests.last.url.queryParameters;
      expect(query['type'], 'anime');
      expect(query.containsKey('genres'), isFalse);
    });

    test('restarts from page one after a filter change', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();
      await cubit.loadMore();

      await cubit.setGenre('bojovik');

      expect(cubit.state.items, hasLength(4));
      expect(cubit.state.meta?.page, 1);
    });

    test('clearFilters resets both pickers', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();
      await cubit.setGenre('bojovik');
      await cubit.setYear('2024');

      await cubit.clearFilters();

      expect(cubit.state.hasActiveFilters, isFalse);
      final query = transport.requests.last.url.queryParameters;
      expect(query.containsKey('genres'), isFalse);
      expect(query.containsKey('year'), isFalse);
    });

    test('does not refetch when the same value is picked again', () async {
      final cubit = CatalogCubit(api);
      await cubit.start();
      await cubit.setGenre('bojovik');
      final count = transport.requests.length;

      await cubit.setGenre('bojovik');

      expect(transport.requests, hasLength(count));
    });

    test(
      'drops a slow response for a filter the user moved away from',
      () async {
        // The first query is slow, the second is instant: without the request
        // token the stale answer would land last and win.
        final slow = FakeTransport({
          '/catalog': (query) => catalogJson(
            page: 1,
            totalPages: 1,
            prefix: query['genres'] ?? 'none',
          ),
        });
        final cubit = CatalogCubit(KinostrainApi(transport: slow));
        await cubit.start();

        slow.latency = const Duration(milliseconds: 50);
        final stale = cubit.setGenre('bojovik');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        slow.latency = Duration.zero;
        final fresh = cubit.setGenre('vestern');

        await Future.wait([stale, fresh]);

        expect(cubit.state.genreSlug, 'vestern');
        expect(cubit.state.items.first.name, startsWith('vestern'));
      },
    );
  });

  group('failure', () {
    test('surfaces a readable message when the network is down', () async {
      final cubit = CatalogCubit(KinostrainApi(transport: OfflineTransport()));

      await cubit.start();

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.error, 'Немає зʼєднання з мережею');
      expect(cubit.state.items, isEmpty);
    });

    test('reports an empty section rather than an error', () async {
      final cubit = CatalogCubit(
        KinostrainApi(
          transport: FakeTransport({
            '/catalog': (_) => jsonEncode({
              'data': <Object>[],
              'meta': {'page': 1, 'perPage': 24, 'total': 0, 'totalPages': 0},
            }),
          }),
        ),
      );

      await cubit.start();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, isEmpty);
      expect(cubit.state.canLoadMore, isFalse);
    });

    test('retry recovers after a failed start', () async {
      var fail = true;
      final cubit = CatalogCubit(
        KinostrainApi(
          transport: FakeTransport({
            '/catalog': (_) {
              if (fail) throw const SocketFailure();
              return catalogJson(page: 1, totalPages: 1);
            },
          }),
        ),
      );
      await cubit.start();
      expect(cubit.state.status.isFailure, isTrue);

      fail = false;
      await cubit.retry();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, hasLength(4));
    });
  });
}
