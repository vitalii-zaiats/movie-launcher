// Walks the main endpoints once and prints what came back.
//
//     dart run example/main.dart
//
// The example needs a transport; `kinostrain_api` itself has no HTTP
// dependency, so it pulls in `kinostrain_api_http` as a dev dependency.
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:kinostrain_api_http/kinostrain_api_http.dart';

Future<void> main() async {
  final api = KinostrainApi(transport: HttpTransport());

  try {
    // What can be filtered on, and how big each section is.
    final filters = await api.catalogFilters();
    for (final entry in filters.byType.entries) {
      print(
        '${entry.key.slug}: ${entry.value.totalCount} titles, '
        '${entry.value.allGenres.length} genres',
      );
    }

    // First page of films.
    final page = await api.catalog(type: ContentType.movie, page: 1);
    print('\nfilms — page ${page.meta.page}/${page.meta.totalPages}');
    for (final card in page.items.take(5)) {
      print(
        '  ${card.name} (${card.yearLabel ?? '—'}) '
        'imdb ${card.imdbMark ?? '—'} · ${card.genres.map((g) => g.name).join(', ')}',
      );
    }

    // Narrow it down with slugs taken from the filters above.
    final action = filters[ContentType.movie]!.popularGenres.first;
    final filtered = await api.catalog(
      type: ContentType.movie,
      genres: [action.slug],
      year: '2024',
    );
    print('\n${action.name} + 2024: ${filtered.meta.total} titles');

    // Detail page of the first film, including where it can be watched.
    final details = await api.content(page.items.first.slug);
    print('\n${details.name} / ${details.originalName}');
    print('  ${details.shortDescription ?? '(no synopsis)'}');
    print(
      '  ${details.time ?? '—'} · ${details.country ?? '—'} · '
      '${details.ageRestrictions ?? 0}+',
    );
    print('  cast: ${details.cast.take(3).map((c) => c.name).join(', ')}');

    final season = details.latestPlayableSeason;
    if (season == null) {
      print('  nothing playable right now');
    } else {
      for (final provider in season.availablePlayers()) {
        for (final source in season.sourcesFor(provider)) {
          print('  $provider · ${source.name} → ${source.link}');
        }
      }
    }

    // Batch lookup, the way a watchlist screen would refresh its cards.
    final watchlist = await api.cards(
      page.items.take(3).map((c) => c.slug).toList(),
    );
    print('\nwatchlist:');
    for (final card in watchlist) {
      print(
        '  ${card.name} — site rating ${card.averageRating ?? '—'} '
        '(${card.ratingsCount ?? 0} votes)',
      );
    }
  } on KinostrainHttpException catch (error) {
    print('API said ${error.statusCode}: ${error.body}');
  } on KinostrainNetworkException catch (error) {
    print('could not reach the API: ${error.cause}');
  } on KinostrainSerializationException catch (error) {
    print('unexpected payload: ${error.message}');
  } finally {
    api.close();
  }
}
