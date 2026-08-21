import 'app.dart';
import 'package.dart';
import 'parser.dart';

/// Fetches a catalogue page and returns its body as text.
///
/// This package makes no requests of its own. Hand it something that does, and
/// timeouts, headers and caching stay in the application where they belong; a
/// test hands it a canned string.
typedef FdroidFetcher = Future<String> Function(Uri url);

/// Raised when the catalogue could not be read.
class FdroidException implements Exception {
  const FdroidException(this.message, {this.url, this.cause});

  final String message;
  final Uri? url;
  final Object? cause;

  @override
  String toString() =>
      'FdroidException: $message${url == null ? '' : ' ($url)'}';
}

/// Where the catalogue lives.
///
/// Separable because F-Droid is not the only repository built this way, and
/// because a mirror is the usual answer to the main host being unreachable.
class FdroidSite {
  const FdroidSite({
    this.search = 'https://search.f-droid.org/',
    this.site = 'https://f-droid.org/',
    this.language = 'en',
  });

  final String search;
  final String site;

  /// Which translation of the names and summaries to ask for.
  final String language;

  static const fdroid = FdroidSite();

  Uri searchUrl(String query) => Uri.parse(
    search,
  ).replace(queryParameters: {'q': query, 'lang': language});

  Uri packageUrl(String packageName) =>
      Uri.parse('$site$language/packages/$packageName/');
}

/// Searches the catalogue and reads an app's builds.
class FdroidClient {
  const FdroidClient({required this.fetch, this.site = FdroidSite.fdroid});

  final FdroidFetcher fetch;
  final FdroidSite site;

  /// Apps matching [query]. Empty for a blank one, without a request.
  Future<List<FdroidApp>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    return parseSearch(await _get(site.searchUrl(trimmed)));
  }

  /// Every build of one app.
  ///
  /// Throws [FdroidException] when the catalogue has no such app — it answers
  /// with a page either way, so "not found" is something only the parser can
  /// tell.
  Future<FdroidPackage> package(String packageName) async {
    final url = site.packageUrl(packageName);
    final parsed = parsePackage(await _get(url));
    if (parsed == null) {
      throw FdroidException('у каталозі немає такого застосунку', url: url);
    }
    return parsed;
  }

  Future<String> _get(Uri url) async {
    try {
      return await fetch(url);
    } on FdroidException {
      rethrow;
    } catch (error) {
      throw FdroidException(
        'не вдалося звернутися до каталогу',
        url: url,
        cause: error,
      );
    }
  }
}
