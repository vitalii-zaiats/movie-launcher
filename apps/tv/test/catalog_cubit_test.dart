import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/features/catalog/catalog_cubit.dart';

import 'support/fake_api.dart';

void main() {
  /// A catalogue whose pages are generated, so paging can be walked.
  FakeTransport catalogTransport({int totalPages = 3}) => FakeTransport({
    '/catalog': (query) => pageJson(
      List.generate(4, (i) {
        final page = int.tryParse(query['page'] ?? '1') ?? 1;
        return 'item-${(page - 1) * 4 + i + 1}';
      }),
      page: int.tryParse(query['page'] ?? '1') ?? 1,
      totalPages: totalPages,
      total: totalPages * 4,
    ),
    '/catalog/filters': (_) => filtersJson(),
  });

  /// Lets the fire-and-forget filters request settle.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('start', () {
    test('loads the first page and the filter vocabulary', () async {
      final cubit = CatalogCubit(KinostrainApi(transport: catalogTransport()));

      await cubit.start();
      await settle();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, hasLength(4));
      expect(cubit.state.canLoadMore, isTrue);
      expect(cubit.state.sectionFilters?.allGenres, isNotEmpty);
    });

    test('opens straight onto the section the menu handed over', () async {
      final transport = catalogTransport();
      final cubit = CatalogCubit(KinostrainApi(transport: transport));

      await cubit.startWith(type: ContentType.anime, genreSlug: 'bojovik');
      await settle();

      expect(cubit.state.type, ContentType.anime);
      expect(cubit.state.genreSlug, 'bojovik');
      final query = transport.requests
          .firstWhere((r) => r.url.path.endsWith('/catalog'))
          .url
          .queryParameters;
      expect(query['type'], 'anime');
      expect(query['genres'], 'bojovik');
    });

    test('a year opens without a genre', () async {
      final transport = catalogTransport();
      final cubit = CatalogCubit(KinostrainApi(transport: transport));

      await cubit.startWith(type: ContentType.movie, yearSlug: '2006-2010');
      await settle();

      final query = transport.requests
          .firstWhere((r) => r.url.path.endsWith('/catalog'))
          .url
          .queryParameters;
      expect(query['year'], '2006-2010');
      expect(query.containsKey('genres'), isFalse);
    });

    test('still shows the grid when the filter request fails', () async {
      final routes = catalogTransport().routes..remove('/catalog/filters');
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

  group('paging', () {
    test('appends the next page instead of replacing it', () async {
      final cubit = CatalogCubit(KinostrainApi(transport: catalogTransport()));
      await cubit.start();

      await cubit.loadMore();

      expect(cubit.state.items, hasLength(8));
      expect(cubit.state.items.first.slug, 'item-1');
      expect(cubit.state.items.last.slug, 'item-8');
      expect(cubit.state.loadingMore, isFalse);
    });

    test('stops asking once the last page is in', () async {
      final transport = catalogTransport(totalPages: 2);
      final cubit = CatalogCubit(KinostrainApi(transport: transport));
      await cubit.start();

      await cubit.loadMore();
      final count = transport.requests.length;
      await cubit.loadMore();

      expect(cubit.state.canLoadMore, isFalse);
      expect(transport.requests, hasLength(count));
    });

    test('keeps what is on screen when the next page fails', () async {
      var call = 0;
      final cubit = CatalogCubit(
        KinostrainApi(
          transport: FakeTransport({
            '/catalog': (query) {
              call++;
              if (call > 1) throw const SocketFailure();
              return pageJson(['a', 'b'], totalPages: 3, total: 12);
            },
          }),
        ),
      );
      await cubit.start();

      await cubit.loadMore();

      expect(cubit.state.status.isSuccess, isTrue);
      expect(cubit.state.items, hasLength(2));
      expect(cubit.state.canLoadMore, isTrue, reason: 'retry stays available');
    });
  });

  group('filters', () {
    test('picking the applied genre again clears it', () async {
      final transport = catalogTransport();
      final cubit = CatalogCubit(KinostrainApi(transport: transport));
      await cubit.start();

      await cubit.toggleGenre('bojovik');
      expect(cubit.state.genreSlug, 'bojovik');

      await cubit.toggleGenre('bojovik');

      expect(cubit.state.genreSlug, isNull);
      expect(cubit.state.hasActiveFilters, isFalse);
      expect(
        transport.requests.last.url.queryParameters.containsKey('genres'),
        isFalse,
      );
    });

    test('drops genre and year when the section changes', () async {
      final cubit = CatalogCubit(KinostrainApi(transport: catalogTransport()));
      await cubit.start();
      await cubit.toggleGenre('bojovik');
      await cubit.toggleYear('2024');

      await cubit.changeType(ContentType.serial);

      expect(cubit.state.type, ContentType.serial);
      expect(cubit.state.genreSlug, isNull);
      expect(cubit.state.yearSlug, isNull);
    });

    test('restarts from page one after a filter change', () async {
      final cubit = CatalogCubit(KinostrainApi(transport: catalogTransport()));
      await cubit.start();
      await cubit.loadMore();
      expect(cubit.state.items, hasLength(8));

      await cubit.toggleGenre('bojovik');

      expect(cubit.state.items, hasLength(4));
      expect(cubit.state.meta?.page, 1);
    });

    test(
      'drops a slow response for a filter already moved away from',
      () async {
        final slow = FakeTransport({
          '/catalog': (query) => pageJson(
            ['${query['genres'] ?? 'none'}-1'],
            totalPages: 1,
            total: 1,
          ),
        });
        final cubit = CatalogCubit(KinostrainApi(transport: slow));
        await cubit.start();

        slow.latency = const Duration(milliseconds: 60);
        final stale = cubit.toggleGenre('bojovik');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        slow.latency = Duration.zero;
        final fresh = cubit.toggleGenre('vestern');

        await Future.wait([stale, fresh]);

        expect(cubit.state.genreSlug, 'vestern');
        expect(cubit.state.items.single.slug, startsWith('vestern'));
      },
    );
  });

  group('failure', () {
    test('surfaces a readable message when the network is down', () async {
      final cubit = CatalogCubit(
        KinostrainApi(transport: FakeTransport(const {})),
      );

      await cubit.start();

      expect(cubit.state.status.isFailure, isTrue);
      expect(cubit.state.error, isNotNull);
    });

    test('an empty section is not an error', () async {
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
  });
}
