import 'dart:convert';

import 'package:kinostrain_api/kinostrain_api.dart';

/// A transport that answers from a routing table keyed by request path.
///
/// The cubits then run the real client and the real parsing, with only the
/// socket replaced.
class FakeTransport implements KinostrainTransport {
  FakeTransport(this.routes);

  final Map<String, String Function(Map<String, String> query)> routes;

  final List<KinostrainRequest> requests = [];

  /// Delays every answer, so a test can watch a slow request lose a race with
  /// a later one.
  Duration latency = Duration.zero;

  @override
  Future<KinostrainResponse> send(KinostrainRequest request) async {
    requests.add(request);
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final path = request.url.path.replaceFirst('/api', '');
    final route = routes[path];
    if (route == null) {
      return KinostrainResponse.text(statusCode: 404, body: '{}');
    }
    return KinostrainResponse.text(
      statusCode: 200,
      body: route(request.url.queryParameters),
    );
  }

  @override
  void close() {}
}

/// Stand-in for a dead network: the client wraps whatever the transport threw.
class SocketFailure implements Exception {
  const SocketFailure();

  @override
  String toString() => 'SocketFailure';
}

Map<String, dynamic> cardJson(String slug, {String name = 'Тайтл'}) => {
  'name': name,
  'originalName': 'Title',
  'slug': slug,
  'type': 'movie',
  'format': 'film',
  'imdbMark': 7.2,
  'posterUrl': 'https://example.test/$slug.webp',
  'sliderUrl': 'https://example.test/$slug-wide.webp',
  'yearStart': 2025,
  'yearEnd': null,
  'genres': [
    {'name': 'драма', 'slug': 'drama'},
  ],
  'seasonsCount': 1,
};

String listJson(List<String> slugs) => jsonEncode({
  'data': [for (final slug in slugs) cardJson(slug)],
});

String pageJson(
  List<String> slugs, {
  int page = 1,
  int totalPages = 1,
  int? total,
}) => jsonEncode({
  'data': [for (final slug in slugs) cardJson(slug)],
  'meta': {
    'page': page,
    'perPage': 24,
    'total': total ?? slugs.length,
    'totalPages': totalPages,
  },
});

/// A `/catalog/filters` body: one popular genre, one other, two year buckets,
/// for every section.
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

String searchJson(List<String> slugs, {String? mark}) => jsonEncode({
  'data': [
    for (final slug in slugs)
      {
        ...cardJson(slug, name: 'Зловісні мерці'),
        if (mark != null) 'highlight': {'name': 'Зловісні <mark>$mark</mark>'},
      },
  ],
});

/// A film with one playable ashdi source.
String detailsJson({
  String slug = 'film',
  bool rightsBlocked = false,
  bool withPlayers = true,
}) => jsonEncode({
  'data': {
    'id': 1,
    'name': 'Фільм',
    'originalName': 'Film',
    'slug': slug,
    'type': 'movie',
    'format': 'film',
    'imdbMark': 7.5,
    'ratingsCount': 3,
    'averageRating': 8,
    'commentsCount': 0,
    'posterUrl': 'https://example.test/p.webp',
    'sliderUrl': 'https://example.test/w.webp',
    'yearStart': 2025,
    'yearEnd': null,
    'genres': [
      {'name': 'драма', 'slug': 'drama'},
    ],
    'ageRestrictions': 16,
    'shortDescription': 'Опис.',
    'time': '1 год 50 хв',
    'country': 'США',
    'seasons': [
      {
        'id': 10,
        'number': 1,
        'description': '',
        'shortDescription': '',
        'frames': <Object>[],
        'playerData': withPlayers
            ? {
                'ashdi': [
                  {'name': 'DniproFilm', 'link': 'https://ashdi.vip/vod/1'},
                ],
              }
            : <String, Object>{},
        'players': ['ashdi'],
        'rightsBlocked': rightsBlocked,
        'readyEpisodesCount': 0,
        'episodes': null,
      },
    ],
    'cast': <Object>[],
    'directors': <Object>[],
    'franchise': null,
  },
});

/// The routing table a happy-path home screen needs.
Map<String, String Function(Map<String, String> query)> homeRoutes() => {
  '/slider': (_) => listJson(['hero-1', 'hero-2']),
  '/trending': (_) => listJson(['trend-1']),
  '/catalog': (query) => pageJson(['cat-${query['type'] ?? 'all'}']),
  '/content/cards': (_) => listJson(['saved-1']),
  '/search': (_) => searchJson(['hit-1'], mark: 'мерці'),
};

/// A series that lists [count] seasons but fills in only [loaded].
///
/// The shape `/content/{slug}` really returns: every season number, and the
/// episodes and players of exactly one of them.
String serialJson({int count = 5, int loaded = 1, String slug = 'show'}) {
  Map<String, dynamic> season(int number) {
    final filled = number == loaded;
    return {
      'id': number,
      'number': number,
      'description': '',
      'shortDescription': '',
      'frames': <Object>[],
      'playerData': filled
          ? {
              '1': {
                'ashdi': [
                  {
                    'name': 'Дубляж',
                    'link': 'https://ashdi.vip/vod/s${number}e1',
                  },
                ],
              },
              '2': {
                'ashdi': [
                  {
                    'name': 'Дубляж',
                    'link': 'https://ashdi.vip/vod/s${number}e2',
                  },
                ],
              },
            }
          : <String, Object>{},
      'players': filled ? ['ashdi'] : null,
      'rightsBlocked': false,
      'readyEpisodesCount': filled ? 2 : 0,
      'episodes': filled
          ? [
              {
                'number': 1,
                'name': 'Перша',
                'airDate': '2020-01-01',
                'ready': true,
              },
              {
                'number': 2,
                'name': 'Друга',
                'airDate': '2020-01-08',
                'ready': true,
              },
            ]
          : null,
    };
  }

  return jsonEncode({
    'data': {
      'id': 1,
      'name': 'Серіал',
      'originalName': 'Show',
      'slug': slug,
      'type': 'serial',
      'format': 'serial',
      'imdbMark': 8.1,
      'ratingsCount': 0,
      'averageRating': null,
      'commentsCount': 0,
      'posterUrl': 'https://example.test/p.webp',
      'sliderUrl': 'https://example.test/w.webp',
      'yearStart': 1999,
      'yearEnd': null,
      'genres': <Object>[],
      'ageRestrictions': 14,
      'shortDescription': 'Опис.',
      'time': '22 хв',
      'country': 'США',
      'seasons': [for (var n = 1; n <= count; n++) season(n)],
      'cast': <Object>[],
      'directors': <Object>[],
      'franchise': null,
    },
  });
}
