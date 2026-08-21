import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:mobile/features/catalog/cubit/catalog_cubit.dart';
import 'package:mobile/features/catalog/view/catalog_page.dart';
import 'package:mobile/features/catalog/widgets/filter_bar.dart';

import 'support/fake_api.dart';

/// These cover the states that do not paint posters. Anything with artwork
/// goes through `CachedNetworkImage`, whose cache manager needs a writable
/// temp directory that the widget tester does not provide — the data flow
/// behind those screens is covered by the cubit tests instead.
void main() {
  Widget wrap(Widget child, {required KinostrainApi api}) {
    return MaterialApp(
      home: RepositoryProvider<KinostrainApi>.value(
        value: api,
        child: BlocProvider(
          create: (_) => CatalogCubit(api)..start(),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets('catalog shows a retry affordance when the network is down', (
    tester,
  ) async {
    final api = KinostrainApi(transport: OfflineTransport());

    await tester.pumpWidget(wrap(const CatalogPage(), api: api));
    await tester.pumpAndSettle();

    expect(find.text('Немає зʼєднання з мережею'), findsOneWidget);
    expect(find.text('Спробувати ще раз'), findsOneWidget);
  });

  testWidgets('catalog explains an empty result instead of looking broken', (
    tester,
  ) async {
    final api = KinostrainApi(
      transport: FakeTransport({
        '/catalog': (_) => jsonEncode({
          'data': <Object>[],
          'meta': {'page': 1, 'perPage': 24, 'total': 0, 'totalPages': 0},
        }),
        '/catalog/filters': (_) => filtersJson(),
      }),
    );

    await tester.pumpWidget(wrap(const CatalogPage(), api: api));
    await tester.pumpAndSettle();

    expect(find.text('За цими фільтрами нічого не знайшлось'), findsOneWidget);
  });

  testWidgets('section chips are rendered from the API vocabulary', (
    tester,
  ) async {
    final api = KinostrainApi(transport: FakeTransport(defaultRoutes()));

    await tester.pumpWidget(wrap(const CatalogPage(), api: api));
    await tester.pump();

    expect(find.text('Фільми'), findsOneWidget);
    expect(find.text('Серіали'), findsOneWidget);
    expect(find.text('Аніме'), findsOneWidget);
  });

  group('FilterBar', () {
    const filters = ContentTypeFilters(
      popularGenres: [Genre(name: 'бойовик', slug: 'bojovik')],
      otherGenres: [Genre(name: 'вестерн', slug: 'vestern')],
      years: [YearOption(name: '2024', slug: '2024')],
      totalCount: 10,
    );

    Widget bar({
      String? genreSlug,
      ValueChanged<String?>? onGenreChanged,
      VoidCallback? onClear,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: FilterBar(
            type: ContentType.movie,
            filters: filters,
            genreSlug: genreSlug,
            yearSlug: null,
            onTypeChanged: (_) {},
            onGenreChanged: onGenreChanged ?? (_) {},
            onYearChanged: (_) {},
            onClear: onClear ?? () {},
          ),
        ),
      );
    }

    testWidgets('picking a genre reports its slug, not its label', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(bar(onGenreChanged: (slug) => picked = slug));

      await tester.tap(find.text('Жанр'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('вестерн').last);
      await tester.pumpAndSettle();

      expect(picked, 'vestern');
    });

    testWidgets('the sheet lists popular genres before the rest', (
      tester,
    ) async {
      await tester.pumpWidget(bar());

      await tester.tap(find.text('Жанр'));
      await tester.pumpAndSettle();

      final popular = tester.getTopLeft(find.text('бойовик').last);
      final other = tester.getTopLeft(find.text('вестерн').last);
      expect(popular.dy, lessThan(other.dy));
    });

    testWidgets('reset appears only while a filter is applied', (tester) async {
      await tester.pumpWidget(bar());
      expect(find.text('Скинути'), findsNothing);

      var cleared = false;
      await tester.pumpWidget(
        bar(genreSlug: 'bojovik', onClear: () => cleared = true),
      );
      await tester.tap(find.text('Скинути'));

      expect(cleared, isTrue);
    });
  });
}
