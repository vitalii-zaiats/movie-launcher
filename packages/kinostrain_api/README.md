# kinostrain_api

Typed Dart client for the public kinostrain.com content API.

No credentials are needed, and the package performs **no I/O of its own** — it
talks to a `KinostrainTransport`, so it works with `http`, `dio`, or anything
else you already have in the app.

## Install

Inside this workspace:

```yaml
dependencies:
  kinostrain_api: ^0.1.0
  kinostrain_api_http: ^0.1.0   # or your own transport
```

## Use

```dart
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:kinostrain_api_http/kinostrain_api_http.dart';

final api = KinostrainApi(transport: HttpTransport());

final page = await api.catalog(type: ContentType.movie, page: 1);
for (final card in page.items) {
  print('${card.name} (${card.yearLabel}) — imdb ${card.imdbMark}');
}

if (page.hasNextPage) {
  await api.catalog(type: ContentType.movie, page: page.meta.nextPage);
}

api.close();
```

Create one instance for the app's lifetime and `close()` it on shutdown.

## Endpoints

| Method | Endpoint | Returns |
| --- | --- | --- |
| `catalog(type:, page:, genres:, year:)` | `GET /catalog` | `Paginated<ContentCard>` |
| `catalogFilters()` | `GET /catalog/filters` | `CatalogFilters` |
| `trending(type:)` | `GET /trending` | `List<ContentCard>` |
| `slider(type:)` | `GET /slider` | `List<ContentCard>` |
| `persons(page:)` | `GET /persons` | `Paginated<Person>` |
| `content(slug)` | `GET /content/{slug}` | `ContentDetails` |
| `comments(id, page:)` | `GET /content/{id}/comments` | `Paginated<JsonMap>` |
| `cards(slugs)` | `POST /content/cards` | `List<ContentCard>` |

`ContentCard` is one class for four endpoints, because the API returns the same
object with varying detail. Fields only some endpoints populate are nullable
and their dartdoc says where they come from.

### Filtering

`genres` and `year` take **slugs**, not display names. Get them from
`catalogFilters()` rather than hardcoding:

```dart
final filters = await api.catalogFilters();
final movies = filters[ContentType.movie]!;

print(movies.totalCount);                    // 3436
final action = movies.popularGenres.first;   // Genre(bojovik)

await api.catalog(
  type: ContentType.movie,
  genres: [action.slug],
  year: '2006-2010',   // years are slugs too: single years and ranges
);
```

### Playback sources

A film is modelled as a single season numbered `1`, which is where the streams
live:

```dart
final details = await api.content('zlovisni-merci-u-vogni');
final season = details.latestPlayableSeason;

for (final provider in season!.availablePlayers) {   // e.g. ['ashdi']
  for (final source in season.sourcesFor(provider)) {
    print('$provider · ${source.name} → ${source.link}');
  }
}
```

`season.players` lists what the site is willing to show, while
`availablePlayers` keeps only providers that really carry a stream — the two
differ often. `season.rightsBlocked` means playback is withheld entirely.

### Comments

`comments()` returns raw `JsonMap`s. Every captured response had an empty
`data` list, so the comment object's shape could not be verified; it is left
untyped rather than guessed at. Inspect one and promote it to a model once the
real fields are known.

## Errors

Every failure is a `KinostrainException`, which is `sealed` — a `switch` over
it is exhaustively checked:

```dart
try {
  await api.content(slug);
} on KinostrainHttpException catch (e) {
  if (e.isNotFound) showEmptyState();
  if (e.isServerError || e.isRateLimited) scheduleRetry();
} on KinostrainNetworkException {
  showOfflineBanner();
} on KinostrainSerializationException catch (e) {
  // The upstream API changed shape; e.message names the field.
  report(e);
}
```

Parsing is deliberately asymmetric: optional fields degrade to `null` when the
API adds or loosens something, while a missing **required** field throws with
the offending path (`ContentDetails.slug`) instead of silently producing a
half-built model.

## Swapping the HTTP library

Implement `KinostrainTransport` — two methods:

```dart
class DioTransport implements KinostrainTransport {
  DioTransport(this._dio);
  final Dio _dio;

  @override
  Future<KinostrainResponse> send(KinostrainRequest request) async {
    final response = await _dio.requestUri<List<int>>(
      request.url,
      data: request.body,
      options: Options(
        method: request.method,
        headers: request.headers,
        responseType: ResponseType.bytes,
        validateStatus: (_) => true,   // let the client map non-2xx
      ),
    );
    return KinostrainResponse.bytes(
      statusCode: response.statusCode ?? 0,
      bodyBytes: Uint8List.fromList(response.data ?? const []),
    );
  }

  @override
  void close() => _dio.close();
}
```

Two rules: do **not** throw on a non-2xx status (return the response, the
client raises `KinostrainHttpException`), and do throw on transport failures
(the client wraps them in `KinostrainNetworkException`). Timeouts are applied
by the client, so behaviour stays identical across adapters.

Hand over bytes when you can. The API sends `application/json` without a
charset, so a library that decodes by content-type header falls back to latin-1
and mangles Cyrillic titles.

## Tests

```bash
dart test
```

The suite runs against fixtures captured from real traffic
(`test/fixtures/`), driven by an in-memory transport — no network, no mocking
library.

## Caveats

- Reverse-engineered from a browser capture, not from official docs; see
  `../../docs/API.md`.
- Multi-value `genres` filtering is sent comma-separated but was never observed
  upstream — the API may ignore the extra values.
- `cards()` preserves neither the requested order nor a one-to-one mapping to
  the slugs you asked for.
- `Season.episodes` and `Season.urlSuffixes` were always `null` in the capture,
  so they stay untyped.
- On Flutter web the API's CORS policy blocks any origin other than
  `https://kinostrain.com`.
