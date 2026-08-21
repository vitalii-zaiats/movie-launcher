import 'dart:async';
import 'dart:convert';

import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:test/test.dart';

import 'support/fake_transport.dart';

void main() {
  group('request building', () {
    test('omits null query parameters', () async {
      final transport = FakeTransport.fixture('catalog_movie_page1.json');
      final api = KinostrainApi(transport: transport);

      await api.catalog(type: ContentType.movie, page: 1);

      expect(
        transport.lastRequest.url.toString(),
        'https://api.kinostrain.com/api/catalog?type=movie&page=1',
      );
      expect(transport.lastRequest.method, 'GET');
    });

    test('sends no query at all when every parameter is null', () async {
      final transport = FakeTransport.fixture('catalog_movie_page1.json');
      final api = KinostrainApi(transport: transport);

      await api.catalog();

      expect(transport.lastRequest.url.query, isEmpty);
      expect(transport.lastRequest.url.path, '/api/catalog');
    });

    test('uses the hyphenated slug for compound content types', () async {
      final transport = FakeTransport.fixture('catalog_movie_page1.json');
      final api = KinostrainApi(transport: transport);

      await api.catalog(type: ContentType.cartoonMovie);

      expect(
        transport.lastRequest.url.queryParameters['type'],
        'cartoon-movie',
      );
    });

    test(
      'joins several genres with a comma and passes year slugs through',
      () async {
        final transport = FakeTransport.fixture('catalog_serial_genre.json');
        final api = KinostrainApi(transport: transport);

        await api.catalog(
          type: ContentType.serial,
          genres: ['bojovik', 'drama'],
          year: '2006-2010',
        );

        final query = transport.lastRequest.url.queryParameters;
        expect(query['genres'], 'bojovik,drama');
        expect(query['year'], '2006-2010');
      },
    );

    test('escapes the slug of a content request', () async {
      final transport = FakeTransport.fixture('content_details.json');
      final api = KinostrainApi(transport: transport);

      await api.content('a b/c');

      expect(transport.lastRequest.url.path, '/api/content/a%20b%2Fc');
    });

    test('honours a custom base url and merges extra headers', () async {
      final transport = FakeTransport.fixture('catalog_movie_page1.json');
      final api = KinostrainApi(
        transport: transport,
        baseUrl: Uri.parse('https://proxy.example/v1/'),
        headers: {'X-Trace': 'abc'},
      );

      await api.catalog();

      expect(
        transport.lastRequest.url.toString(),
        'https://proxy.example/v1/catalog',
      );
      expect(transport.lastRequest.headers['X-Trace'], 'abc');
      expect(transport.lastRequest.headers['Accept'], 'application/json');
    });

    test('posts the slug list as a JSON body', () async {
      final transport = FakeTransport.fixture('content_cards.json');
      final api = KinostrainApi(transport: transport);

      await api.cards(['lihtari', 'grifini-sim-anin']);

      final request = transport.lastRequest;
      expect(request.method, 'POST');
      expect(request.headers['Content-Type'], 'application/json');
      expect(jsonDecode(request.body!), {
        'slugs': ['lihtari', 'grifini-sim-anin'],
      });
    });

    test(
      'short-circuits an empty card request without touching the network',
      () async {
        final transport = FakeTransport.fixture('content_cards.json');
        final api = KinostrainApi(transport: transport);

        expect(await api.cards([]), isEmpty);
        expect(transport.requests, isEmpty);
      },
    );

    test('addresses comments by numeric id', () async {
      final transport = FakeTransport.fixture('comments_empty.json');
      final api = KinostrainApi(transport: transport);

      await api.comments(458, page: 1);

      expect(transport.lastRequest.url.path, '/api/content/458/comments');
      expect(transport.lastRequest.url.queryParameters['page'], '1');
    });
  });

  group('catalog', () {
    test('parses cards and pagination from a captured response', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('catalog_movie_page1.json'),
      );

      final page = await api.catalog(type: ContentType.movie, page: 1);

      expect(page.items, hasLength(24));
      expect(page.meta.page, 1);
      expect(page.meta.perPage, 24);
      expect(page.meta.total, 3436);
      expect(page.meta.totalPages, 144);
      expect(page.hasNextPage, isTrue);
      expect(page.meta.nextPage, 2);

      final first = page.items.first;
      expect(first.slug, 'odna-mila-rozdil-drugij');
      expect(first.name, 'Одна миля: Розділ другий');
      expect(first.type, ContentType.movie);
      expect(first.typeRaw, 'movie');
      expect(first.format, 'film');
      expect(first.isSeries, isFalse);
      expect(first.seasonsCount, 1);
      expect(first.yearStart, 2026);
      expect(first.yearLabel, '2026');
      expect(
        first.genres.map((g) => g.slug),
        containsAll(['kriminal', 'drama', 'eksn']),
      );
      expect(first.lastUpdatePage, isNotNull);
      expect(first.lastUpdatePage!.year, 2026);
    });

    test('widens an integer imdbMark to a double', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('catalog_movie_page1.json'),
      );

      final page = await api.catalog();

      // The fixture sends `"imdbMark": 5` for this title, not `5.0`.
      expect(page.items.first.imdbMark, 5.0);
    });
  });

  group('filters', () {
    test('groups genres and years per section', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('catalog_filters.json'),
      );

      final filters = await api.catalogFilters();

      expect(filters.byType.keys, containsAll(ContentType.values));
      expect(filters.unknownTypeKeys, isEmpty);

      final movies = filters[ContentType.movie]!;
      expect(movies.totalCount, 3436);
      expect(movies.popularGenres, hasLength(11));
      expect(movies.otherGenres, hasLength(31));
      expect(movies.allGenres, hasLength(42));
      expect(movies.years, hasLength(12));
      expect(movies.genreBySlug('bojovik')?.name, isNotEmpty);
      expect(movies.genreBySlug('nope'), isNull);
    });

    test('flags year buckets that span a range', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('catalog_filters.json'),
      );

      final years = (await api.catalogFilters())[ContentType.movie]!.years;

      expect(years.firstWhere((y) => y.slug == '2024').isRange, isFalse);
      expect(years.firstWhere((y) => y.slug == '2006-2010').isRange, isTrue);
    });

    test('keeps unknown sections aside instead of failing', () async {
      final api = KinostrainApi(
        transport: FakeTransport.json(
          '{"movie":{"genres":{"popular":[],"other":[]},"years":[],'
          '"totalCount":1},"documentary":{"genres":{},"years":[],'
          '"totalCount":2}}',
        ),
      );

      final filters = await api.catalogFilters();

      expect(filters.byType.keys, [ContentType.movie]);
      expect(filters.unknownTypeKeys, ['documentary']);
    });
  });

  group('trending and slider', () {
    test('trending carries the fields catalog cards lack', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('trending_movie.json'),
      );

      final items = await api.trending(type: ContentType.movie);

      expect(items, isNotEmpty);
      expect(items.first.shortDescription, isNotNull);
      expect(items.first.country, isNotNull);
      expect(items.first.sliderUrl, isNotNull);
      expect(items.first.sliderPosterUrl, isNotNull);
    });

    test('slider carries trailer id and age restriction', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('slider_movie.json'),
      );

      final items = await api.slider(type: ContentType.movie);

      expect(items, isNotEmpty);
      expect(items.any((c) => c.trailerYoutubeId != null), isTrue);
      expect(items.any((c) => c.ageRestrictions != null), isTrue);
    });
  });

  group('search', () {
    test('parses hits and the matched span', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('search.json'),
      );

      final results = await api.search('мерц');

      expect(results, isNotEmpty);
      final first = results.first;
      expect(first.card.slug, isNotEmpty);
      expect(first.card.name, isNotEmpty);
      expect(first.highlightedName, contains('<mark>'));

      final spans = first.nameSpans();
      expect(spans.any((span) => span.matched), isTrue);
      // The runs put back together are the plain name again.
      expect(spans.map((span) => span.text).join(), first.card.name);
    });

    test('sends the query and the limit', () async {
      final transport = FakeTransport.fixture('search.json');
      final api = KinostrainApi(transport: transport);

      await api.search('  мерц  ', limit: 4);

      final query = transport.lastRequest.url.queryParameters;
      expect(query['q'], 'мерц', reason: 'the query is trimmed');
      expect(query['limit'], '4');
    });

    test('does not call the API below two characters', () async {
      final transport = FakeTransport.fixture('search.json');
      final api = KinostrainApi(transport: transport);

      expect(await api.search('з'), isEmpty);
      expect(await api.search(''), isEmpty);
      expect(await api.search('  '), isEmpty);
      expect(transport.requests, isEmpty);
    });

    test('falls back to the plain name when nothing was marked', () async {
      final api = KinostrainApi(
        transport: FakeTransport.json(
          '{"data":[{"name":"Дріт мерця","originalName":"Dead Man\u0027s Wire",'
          '"slug":"drit-merca","type":"movie","format":"film","posterUrl":"u"}]}',
        ),
      );

      final result = (await api.search('дріт')).single;

      expect(result.highlightedName, isNull);
      expect(result.nameSpans(), [
        const NameSpan('Дріт мерця', matched: false),
      ]);
      // A search hit carries no genres, and that is not a parse failure.
      expect(result.card.genres, isEmpty);
      expect(result.card.seasonsCount, 0);
    });

    test('a malformed highlight degrades to the plain name', () async {
      final api = KinostrainApi(
        transport: FakeTransport.json(
          '{"data":[{"name":"Дріт","originalName":"Wire","slug":"d",'
          '"type":"movie","format":"film","posterUrl":"u",'
          '"highlight":{"name":"Др<mark>іт"}}]}',
        ),
      );

      final spans = (await api.search('дріт')).single.nameSpans();

      expect(spans.map((span) => span.text).join(), 'Др<mark>іт');
      expect(spans.every((span) => !span.matched), isTrue);
    });
  });

  group('persons', () {
    test('parses the directory page', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('persons.json'),
      );

      final page = await api.persons(page: 1);

      expect(page.meta.total, 34219);
      final first = page.items.first;
      expect(first.slug, 'inde-navarrette');
      expect(first.gender, Gender.female);
      expect(first.careerRoles, ['actor']);
      expect(first.isActor, isTrue);
      expect(first.isDirector, isFalse);
    });
  });

  group('content details', () {
    test('parses a film, its season and its players', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details.json'),
      );

      final details = await api.content('zlovisni-merci-u-vogni');

      expect(details.id, 4953);
      expect(details.name, 'Зловісні мерці у вогні');
      expect(details.type, ContentType.movie);
      expect(details.isSeries, isFalse);
      expect(details.imdbMark, 6.4);
      expect(details.averageRating, 6);
      expect(details.ratingsCount, 5);
      expect(details.commentsCount, 1);
      expect(details.ageRestrictions, 18);
      expect(details.time, '1 год 50 хв');
      expect(details.country, 'США');
      expect(details.cast, hasLength(10));
      expect(details.directors, hasLength(1));
      expect(details.directors.single.character, isNull);
      expect(details.franchise, isNull);

      final season = details.seasons.single;
      expect(season.id, 7892);
      expect(season.number, 1);
      expect(season.frames, hasLength(8));
      expect(season.rightsBlocked, isFalse);
      expect(season.players, ['ashdi', 'tortuga', 'vidsrc']);
      // Only `ashdi` actually carries streams in this payload.
      expect(season.availablePlayers(), ['ashdi']);
      expect(season.sourcesFor('vidsrc'), isEmpty);
      expect(season.sourcesFor('ashdi').first.name, 'DniproFilm');
      expect(
        season.sourcesFor('ashdi').first.link,
        'https://ashdi.vip/vod/276636',
      );
      expect(season.isPlayable, isTrue);
      expect(details.isPlayable, isTrue);
      expect(details.latestPlayableSeason, season);

      // A film carries no episode list, and `urlSuffixes` stays unverified.
      expect(season.isEpisodic, isFalse);
      expect(season.episodes, isEmpty);
      expect(season.urlSuffixes, isNull);
    });

    test('parses a series whose streams are keyed by episode', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details_serial.json'),
      );

      final details = await api.content('zovnisni-milini');
      final season = details.seasons.first;

      expect(details.isSeries, isTrue);
      expect(
        season.isEpisodic,
        isTrue,
        reason: 'a series keys playerData by episode number, not provider',
      );
      expect(
        season.playerData,
        isEmpty,
        reason: 'the film-shaped map is unused',
      );
      expect(season.playableEpisodes, [1, 2, 3]);
      expect(season.isPlayable, isTrue);

      // Episodes are a real list on a series, unlike on a film.
      expect(season.episodes.map((e) => e.number), [1, 2, 3]);
      expect(season.episodes.first.name, isNotEmpty);
      expect(season.episodes.first.ready, isTrue);
      expect(season.episodes.first.airDate?.year, 2020);
    });

    test('asks for one season by number', () async {
      final transport = FakeTransport.fixture('content_details_serial.json');
      final api = KinostrainApi(transport: transport);

      await api.content('grifini-sim-anin', season: 18);

      expect(transport.lastRequest.url.path, '/api/content/grifini-sim-anin');
      expect(transport.lastRequest.url.queryParameters['season'], '18');
    });

    test('sends no season parameter when none was asked for', () async {
      final transport = FakeTransport.fixture('content_details_serial.json');
      final api = KinostrainApi(transport: transport);

      await api.content('x');

      expect(transport.lastRequest.url.query, isEmpty);
    });

    test('tells a season that was not fetched from one with nothing in it',
        () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details_serial.json'),
      );

      final seasons = (await api.content('x')).seasons;

      // The API fills in one season and returns the rest as bare numbers.
      expect(seasons.first.isLoaded, isTrue);
      expect(seasons.first.episodes, isNotEmpty);
      expect(seasons.last.isLoaded, isFalse,
          reason: 'no players, no episodes, no streams — never fetched');
      expect(seasons.last.number, isPositive,
          reason: 'the number is all an unfetched season carries');
    });

    test('a film is loaded by definition', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details.json'),
      );

      expect((await api.content('x')).seasons.single.isLoaded, isTrue);
    });

    test('finds the first and last playable season of a sparse series',
        () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details_serial.json'),
      );

      final details = await api.content('x');

      // The fixture lists two seasons and fills in only the first — the shape
      // a long-running show takes when the site has not backfilled it.
      expect(details.seasons, hasLength(2));
      expect(details.seasons.last.isPlayable, isFalse);
      expect(details.firstPlayableSeason?.number, 1);
      expect(details.latestPlayableSeason?.number, 1);
    });

    test('resolves sources for a specific episode', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details_serial.json'),
      );

      final season = (await api.content('x')).seasons.first;

      expect(season.availablePlayers(episode: 1), contains('ashdi'));
      expect(season.sourcesFor('ashdi', episode: 1), isNotEmpty);
      expect(
        season.sourcesFor('ashdi', episode: 1).first.link,
        startsWith('https://ashdi.vip/'),
      );
      // Different episodes are genuinely different streams.
      expect(
        season.sourcesFor('ashdi', episode: 1).first.link,
        isNot(season.sourcesFor('ashdi', episode: 2).first.link),
      );
      expect(season.sourcesFor('ashdi', episode: 99), isEmpty);
    });

    test(
      'falls back to the first playable episode when none is named',
      () async {
        final api = KinostrainApi(
          transport: FakeTransport.fixture('content_details_serial.json'),
        );

        final season = (await api.content('x')).seasons.first;

        expect(season.availablePlayers(), season.availablePlayers(episode: 1));
      },
    );

    test(
      'a season the API has not filled in yet reports nothing playable',
      () async {
        final api = KinostrainApi(
          transport: FakeTransport.fixture('content_details_serial.json'),
        );

        final season = (await api.content('x')).seasons[1];

        expect(season.isEpisodic, isFalse);
        expect(season.isPlayable, isFalse);
        expect(season.availablePlayers(), isEmpty);
        expect(season.episodes, isEmpty);
      },
    );

    test('parses a franchise and marks the current entry', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_details_franchise.json'),
      );

      final details = await api.content('odna-mila-rozdil-drugij');

      final franchise = details.franchise!;
      expect(franchise.slug, 'one-mile-collection');
      expect(franchise.items, hasLength(2));
      expect(franchise.current?.slug, 'odna-mila-rozdil-drugij');
      expect(franchise.items.where((i) => i.isCurrent), hasLength(1));
    });

    test('cards batch carries the site rating', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('content_cards.json'),
      );

      final cards = await api.cards(['lihtari', 'grifini-sim-anin']);

      expect(cards.map((c) => c.slug), ['lihtari', 'grifini-sim-anin']);
      expect(cards.first.averageRating, 10);
      expect(cards.first.ratingsCount, 4);
    });
  });

  group('comments', () {
    test('returns raw maps and an empty page for a title with none', () async {
      final api = KinostrainApi(
        transport: FakeTransport.fixture('comments_empty.json'),
      );

      final page = await api.comments(458);

      expect(page.items, isEmpty);
      expect(page.meta.perPage, 10);
      expect(page.meta.totalPages, 0);
      expect(page.hasNextPage, isFalse);
    });
  });

  group('failures', () {
    test('maps a non-2xx status to KinostrainHttpException', () async {
      final api = KinostrainApi(
        transport: FakeTransport.json('{"message":"nope"}', statusCode: 404),
      );

      await expectLater(
        api.content('missing'),
        throwsA(
          isA<KinostrainHttpException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.isNotFound, 'isNotFound', isTrue)
              .having((e) => e.body, 'body', contains('nope')),
        ),
      );
    });

    test('flags retryable server errors', () async {
      final api = KinostrainApi(
        transport: FakeTransport.json('boom', statusCode: 503),
      );

      await expectLater(
        api.catalog(),
        throwsA(
          isA<KinostrainHttpException>().having(
            (e) => e.isServerError,
            'isServerError',
            isTrue,
          ),
        ),
      );
    });

    test('wraps a transport failure in KinostrainNetworkException', () async {
      final api = KinostrainApi(
        transport: FakeTransport.failing(const SocketFailure()),
      );

      await expectLater(
        api.catalog(),
        throwsA(
          isA<KinostrainNetworkException>().having(
            (e) => e.cause,
            'cause',
            isA<SocketFailure>(),
          ),
        ),
      );
    });

    test('treats a timeout as a network failure', () async {
      final api = KinostrainApi(
        transport: FakeTransport(
          (_) => Future.delayed(
            const Duration(milliseconds: 200),
            () => KinostrainResponse.text(statusCode: 200, body: '{}'),
          ),
        ),
        timeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        api.catalog(),
        throwsA(
          isA<KinostrainNetworkException>().having(
            (e) => e.cause,
            'cause',
            isA<TimeoutException>(),
          ),
        ),
      );
    });

    test('rejects a body that is not JSON', () async {
      final api = KinostrainApi(transport: FakeTransport.json('<html>'));

      await expectLater(
        api.catalog(),
        throwsA(isA<KinostrainSerializationException>()),
      );
    });

    test('rejects a JSON array where an object is expected', () async {
      final api = KinostrainApi(transport: FakeTransport.json('[]'));

      await expectLater(
        api.catalog(),
        throwsA(isA<KinostrainSerializationException>()),
      );
    });

    test('names the offending field when a required one is missing', () async {
      final api = KinostrainApi(
        transport: FakeTransport.json(
          '{"data":{"id":1,"name":"x","originalName":"x","type":"movie",'
          '"format":"film","posterUrl":"u"}}',
        ),
      );

      await expectLater(
        api.content('x'),
        throwsA(
          isA<KinostrainSerializationException>().having(
            (e) => e.message,
            'message',
            contains('ContentDetails.slug'),
          ),
        ),
      );
    });

    test('reports a paginated response that lost its meta block', () async {
      final api = KinostrainApi(transport: FakeTransport.json('{"data":[]}'));

      await expectLater(
        api.persons(),
        throwsA(
          isA<KinostrainSerializationException>().having(
            (e) => e.message,
            'message',
            contains('meta'),
          ),
        ),
      );
    });
  });

  group('lifecycle', () {
    test('close() closes the transport', () {
      final transport = FakeTransport.json('{}');
      KinostrainApi(transport: transport).close();

      expect(transport.closed, isTrue);
    });
  });
}

/// Stand-in for a `dart:io` SocketException, which the core package cannot
/// import.
class SocketFailure implements Exception {
  const SocketFailure();
}
