import 'dart:async';
import 'dart:convert';

import 'package:meta/meta.dart';

import 'exceptions.dart';
import 'json.dart';
import 'models/catalog_filters.dart';
import 'models/content_card.dart';
import 'models/content_details.dart';
import 'models/content_type.dart';
import 'models/paginated.dart';
import 'models/person.dart';
import 'models/search_result.dart';
import 'transport.dart';

/// Client for the public kinostrain.com content API.
///
/// The API needs no credentials. The client performs no I/O itself — supply a
/// [KinostrainTransport] and it stays independent of any HTTP library:
///
/// ```dart
/// import 'package:kinostrain_api/kinostrain_api.dart';
/// import 'package:kinostrain_api_http/kinostrain_api_http.dart';
///
/// final api = KinostrainApi(transport: HttpTransport());
/// final page = await api.catalog(type: ContentType.movie, page: 1);
/// api.close();
/// ```
///
/// Every method throws a [KinostrainException] subclass on failure:
/// [KinostrainHttpException] for a non-2xx status, [KinostrainNetworkException]
/// when the request never completed, [KinostrainSerializationException] when
/// the payload no longer matches the expected shape.
///
/// **Flutter web:** the API sends
/// `access-control-allow-origin: https://kinostrain.com`, so browser requests
/// from any other origin are blocked by CORS. Native targets are unaffected;
/// route web builds through your own proxy.
class KinostrainApi {
  /// Creates a client on top of [transport].
  ///
  /// [headers] are merged into every request, overriding the defaults.
  /// [timeout] is applied by the client around the transport call, so it
  /// behaves identically no matter which HTTP library backs it.
  KinostrainApi({
    required KinostrainTransport transport,
    Uri? baseUrl,
    Map<String, String>? headers,
    this.timeout = const Duration(seconds: 20),
  }) : _transport = transport,
       baseUrl = baseUrl ?? defaultBaseUrl,
       _headers = {'Accept': 'application/json', ...?headers};

  /// `https://api.kinostrain.com/api`
  static final Uri defaultBaseUrl = Uri.parse('https://api.kinostrain.com/api');

  /// Root every path is appended to. A trailing slash is ignored.
  final Uri baseUrl;

  /// Applied per request; exceeding it fails with
  /// [KinostrainNetworkException].
  final Duration timeout;

  final KinostrainTransport _transport;
  final Map<String, String> _headers;

  /// Paged list of content, optionally narrowed by section, genre and year.
  ///
  /// [genres] and [year] take **slugs** from [catalogFilters], not display
  /// names — `bojovik`, `2006-2010`. Only single-genre filtering was observed
  /// upstream; several values are sent comma-separated, which the API may or
  /// may not honour.
  Future<Paginated<ContentCard>> catalog({
    ContentType? type,
    int? page,
    List<String>? genres,
    String? year,
  }) async {
    final json = await _getJson('/catalog', {
      'type': type?.slug,
      'page': page?.toString(),
      'genres': (genres == null || genres.isEmpty) ? null : genres.join(','),
      'year': year,
    });
    return Paginated.fromJson(json, ContentCard.fromJson);
  }

  /// Genre and year options for every section, plus per-section title counts.
  ///
  /// Static enough to cache for the session — it changes only when a genre is
  /// added.
  Future<CatalogFilters> catalogFilters() async {
    final json = await _getJson('/catalog/filters');
    return CatalogFilters.fromJson(json);
  }

  /// Currently trending titles, richer than [catalog] cards
  /// (`shortDescription`, `country`, wide artwork). Not paginated.
  Future<List<ContentCard>> trending({ContentType? type}) async {
    final json = await _getJson('/trending', {'type': type?.slug});
    return json.listOf('data', ContentCard.fromJson);
  }

  /// Hero-slider titles, with [ContentCard.trailerYoutubeId] and
  /// [ContentCard.ageRestrictions] filled in. Not paginated.
  Future<List<ContentCard>> slider({ContentType? type}) async {
    final json = await _getJson('/slider', {'type': type?.slug});
    return json.listOf('data', ContentCard.fromJson);
  }

  /// Titles matching [query].
  ///
  /// The endpoint answers nothing at all below two characters, so a shorter
  /// query short-circuits here rather than costing a round trip — which is what
  /// makes this safe to call on every keystroke.
  ///
  /// [limit] caps the result count; the server's own default is 10. There is no
  /// pagination and no `meta` block, so what comes back is all there is.
  Future<List<SearchResult>> search(String query, {int? limit}) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    final json = await _getJson('/search', {
      'q': trimmed,
      'limit': limit?.toString(),
    });
    return json.listOf('data', SearchResult.fromJson);
  }

  /// Paged directory of actors and directors.
  Future<Paginated<Person>> persons({int? page}) async {
    final json = await _getJson('/persons', {'page': page?.toString()});
    return Paginated.fromJson(json, Person.fromJson);
  }

  /// Full detail payload for one title, addressed by its slug.
  ///
  /// A series lists **every** season it ever had, but fills in the episodes and
  /// players of only one of them. Pass [season] to fill in a different one —
  /// the others come back empty either way, so an empty season means "not
  /// fetched yet", never "nothing to watch". [Season.isLoaded] tells them
  /// apart.
  ///
  /// Throws [KinostrainHttpException] with `isNotFound` for an unknown slug.
  Future<ContentDetails> content(String slug, {int? season}) async {
    final json = await _getJson(
      '/content/${Uri.encodeComponent(slug)}',
      {'season': season?.toString()},
    );
    final data = json.mapOrNull('data');
    if (data == null) {
      throw KinostrainSerializationException(
        'expected a `data` object for content `$slug`',
      );
    }
    return ContentDetails.fromJson(data);
  }

  /// Cards for several slugs in one round trip — what the site uses to render
  /// a stored watchlist.
  ///
  /// These cards additionally carry [ContentCard.averageRating] and
  /// [ContentCard.ratingsCount]. The response is not guaranteed to preserve
  /// the requested order, nor to contain an entry for every slug.
  Future<List<ContentCard>> cards(List<String> slugs) async {
    if (slugs.isEmpty) return const [];
    final json = await _postJson('/content/cards', {'slugs': slugs});
    return json.listOf('data', ContentCard.fromJson);
  }

  /// Paged comments for a title, addressed by its **numeric**
  /// [ContentDetails.id] — this endpoint does not accept the slug.
  ///
  /// Entries come back as raw JSON maps: every captured response had an empty
  /// `data` list, so the comment object's shape could not be verified and is
  /// deliberately not guessed at. Inspect a map to learn the real fields, then
  /// promote it to a typed model.
  Future<Paginated<JsonMap>> comments(int contentId, {int? page}) async {
    final json = await _getJson('/content/$contentId/comments', {
      'page': page?.toString(),
    });
    return Paginated.fromJson(json, (item) => item);
  }

  /// Closes the underlying [KinostrainTransport].
  ///
  /// Skip it when the transport is shared with other code — closing is the
  /// owner's job.
  void close() => _transport.close();

  /// Builds the absolute [Uri] for [path], dropping query entries whose value
  /// is `null`. Visible for tests.
  @visibleForTesting
  Uri uriFor(String path, [Map<String, String?> query = const {}]) {
    final base = baseUrl.toString().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base$path');
    final params = <String, String>{
      ...uri.queryParameters,
      for (final entry in query.entries)
        if (entry.value != null) entry.key: entry.value!,
    };
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  Future<JsonMap> _getJson(
    String path, [
    Map<String, String?> query = const {},
  ]) {
    return _send(
      KinostrainRequest(
        method: 'GET',
        url: uriFor(path, query),
        headers: _headers,
      ),
    );
  }

  Future<JsonMap> _postJson(String path, JsonMap body) {
    return _send(
      KinostrainRequest(
        method: 'POST',
        url: uriFor(path),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
    );
  }

  Future<JsonMap> _send(KinostrainRequest request) async {
    final uri = request.url;
    final KinostrainResponse response;
    try {
      response = await _transport.send(request).timeout(timeout);
    } on KinostrainException {
      rethrow;
    } catch (error) {
      throw KinostrainNetworkException(uri, error);
    }

    // `KinostrainResponse.body` decodes as UTF-8 regardless of what the
    // adapter saw: the API answers `application/json` with no charset, and a
    // latin-1 fallback would mangle every Cyrillic title.
    final text = response.body;

    if (!response.isSuccess) {
      throw KinostrainHttpException(
        statusCode: response.statusCode,
        uri: uri,
        body: text.length > 512 ? '${text.substring(0, 512)}…' : text,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (error) {
      throw KinostrainSerializationException(
        'response from $uri is not valid JSON',
        cause: error,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw KinostrainSerializationException(
        'expected a JSON object from $uri, got ${decoded.runtimeType}',
      );
    }
    return decoded;
  }
}
