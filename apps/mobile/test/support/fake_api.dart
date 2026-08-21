import 'dart:convert';

import 'package:kinostrain_api/kinostrain_api.dart';

/// A transport that answers from a routing table keyed by request path.
///
/// Building the app's tests on the transport seam means the cubits and widgets
/// run exactly the code they run in production — real `KinostrainApi`, real
/// parsing — with only the socket replaced.
class FakeTransport implements KinostrainTransport {
  FakeTransport(this.routes);

  /// Path (without the `/api` prefix) to a JSON body builder that receives the
  /// query parameters.
  final Map<String, String Function(Map<String, String> query)> routes;

  final List<KinostrainRequest> requests = [];

  /// Delays every answer, so a test can observe the in-flight state.
  Duration latency = Duration.zero;

  @override
  Future<KinostrainResponse> send(KinostrainRequest request) async {
    requests.add(request);
    if (latency > Duration.zero) await Future<void>.delayed(latency);

    final path = request.url.path.replaceFirst('/api', '');
    final route = routes[path];
    if (route == null) {
      return KinostrainResponse.text(
        statusCode: 404,
        body: '{"message":"no route for $path"}',
      );
    }
    return KinostrainResponse.text(
      statusCode: 200,
      body: route(request.url.queryParameters),
    );
  }

  @override
  void close() {}
}

/// Always fails, the way a device in airplane mode would.
class OfflineTransport implements KinostrainTransport {
  @override
  Future<KinostrainResponse> send(KinostrainRequest request) async =>
      throw const SocketFailure();

  @override
  void close() {}
}

class SocketFailure implements Exception {
  const SocketFailure();
}

/// Builds a `/catalog` page body with [count] generated cards.
String catalogJson({
  required int page,
  required int totalPages,
  int count = 4,
  int total = 100,
  String prefix = 'Фільм',
}) {
  final items = List.generate(count, (index) {
    final n = (page - 1) * count + index + 1;
    return {
      'name': '$prefix $n',
      'originalName': 'Movie $n',
      'slug': 'movie-$n',
      'type': 'movie',
      'format': 'film',
      'imdbMark': 7,
      'posterUrl': 'https://example.test/$n.webp',
      'yearStart': 2024,
      'yearEnd': null,
      'genres': [
        {'name': 'драма', 'slug': 'drama'},
      ],
      'seasonsCount': 1,
    };
  });

  return jsonEncode({
    'data': items,
    'meta': {
      'page': page,
      'perPage': count,
      'total': total,
      'totalPages': totalPages,
    },
  });
}

/// A `/catalog/filters` body with one popular genre and two year buckets.
String filtersJson() => jsonEncode({
  for (final type in [
    'movie',
    'serial',
    'cartoon-movie',
    'cartoon-series',
    'anime',
  ])
    type: {
      'genres': {
        'popular': [
          {'name': 'бойовик', 'slug': 'bojovik'},
        ],
        'other': [
          {'name': 'вестерн', 'slug': 'vestern'},
        ],
      },
      'years': [
        {'name': '2024', 'slug': '2024'},
        {'name': '2006-2010', 'slug': '2006-2010'},
      ],
      'totalCount': 100,
    },
});

/// A `/content/{slug}` body for a playable film.
String detailsJson({
  String slug = 'movie-1',
  bool rightsBlocked = false,
  bool withPlayers = true,
}) => jsonEncode({
  'data': {
    'id': 1,
    'name': 'Фільм 1',
    'originalName': 'Movie 1',
    'slug': slug,
    'type': 'movie',
    'format': 'film',
    'imdbMark': 7.5,
    'ratingsCount': 3,
    'averageRating': 8,
    'commentsCount': 0,
    'posterUrl': 'https://example.test/1.webp',
    'sliderUrl': 'https://example.test/1-wide.webp',
    'yearStart': 2024,
    'yearEnd': null,
    'genres': [
      {'name': 'драма', 'slug': 'drama'},
    ],
    'ageRestrictions': 16,
    'shortDescription': 'Опис фільму.',
    'time': '1 год 50 хв',
    'country': 'США',
    'seasons': [
      {
        'id': 10,
        'number': 1,
        'description': '',
        'shortDescription': '',
        'releaseDate': null,
        'posterUrl': null,
        'trailerYoutubeId': null,
        'frames': <Object>[],
        'playerData': withPlayers
            ? {
                'ashdi': [
                  {'name': 'DniproFilm', 'link': 'https://ashdi.vip/vod/1'},
                ],
              }
            : <String, Object>{},
        'players': ['ashdi', 'tortuga'],
        'rightsBlocked': rightsBlocked,
        'lastReadyEpisode': null,
        'readyEpisodesCount': 0,
        'episodes': null,
        'urlSuffixes': null,
        'lastUrlSuffix': null,
      },
    ],
    'cast': [
      {
        'name': 'Актор',
        'originalName': 'Actor',
        'slug': 'actor',
        'character': 'Головна роль',
        'posterUrl': null,
        'gender': 2,
      },
    ],
    'directors': <Object>[],
    'trailerYoutubeId': null,
    'franchise': null,
  },
});

/// The routing table the app's happy path needs.
Map<String, String Function(Map<String, String> query)> defaultRoutes() => {
  '/catalog': (query) =>
      catalogJson(page: int.tryParse(query['page'] ?? '1') ?? 1, totalPages: 3),
  '/catalog/filters': (_) => filtersJson(),
  '/trending': (_) => jsonEncode({'data': <Object>[]}),
  '/slider': (_) => jsonEncode({'data': <Object>[]}),
  '/content/movie-1': (_) => detailsJson(),
};
