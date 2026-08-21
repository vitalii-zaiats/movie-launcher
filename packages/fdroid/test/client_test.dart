import 'dart:io';

import 'package:fdroid/fdroid.dart';
import 'package:test/test.dart';

/// A fetcher that answers from a table and remembers what it was asked.
class FakeFetcher {
  FakeFetcher(this.pages);

  final Map<String, String> pages;
  final List<Uri> asked = [];

  Future<String> call(Uri url) async {
    asked.add(url);
    final body = pages[url.path] ?? pages[url.toString()];
    if (body == null) throw const SocketException('nothing there');
    return body;
  }
}

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  test('search asks the catalogue for the query in its own language', () async {
    final fetcher = FakeFetcher({'/': fixture('search-vlc.html')});
    final client = FdroidClient(fetch: fetcher.call);

    final results = await client.search('vlc');

    expect(results.map((app) => app.packageName), contains('org.videolan.vlc'));
    expect(fetcher.asked.single.host, 'search.f-droid.org');
    expect(fetcher.asked.single.queryParameters['q'], 'vlc');
    expect(fetcher.asked.single.queryParameters['lang'], 'en');
  });

  test('a blank query never leaves the box', () async {
    final fetcher = FakeFetcher(const {});
    final client = FdroidClient(fetch: fetcher.call);

    expect(await client.search('   '), isEmpty);
    expect(fetcher.asked, isEmpty);
  });

  test('reads an app page into its builds', () async {
    final fetcher = FakeFetcher({
      '/en/packages/org.videolan.vlc/': fixture('package-vlc.html'),
    });
    final client = FdroidClient(fetch: fetcher.call);

    final package = await client.package('org.videolan.vlc');

    expect(package.packageName, 'org.videolan.vlc');
    expect(package.bestFor(['arm64-v8a'])?.abis, ['arm64-v8a']);
  });

  test('an app the catalogue does not have is a readable failure', () async {
    final fetcher = FakeFetcher({
      '/en/packages/nope.nope/': '<html><body>Page not found</body></html>',
    });
    final client = FdroidClient(fetch: fetcher.call);

    expect(
      () => client.package('nope.nope'),
      throwsA(
        isA<FdroidException>().having(
          (error) => error.message,
          'message',
          contains('немає'),
        ),
      ),
    );
  });

  test('a dead network is wrapped, not leaked', () async {
    final client = FdroidClient(fetch: FakeFetcher(const {}).call);

    expect(
      () => client.search('vlc'),
      throwsA(
        isA<FdroidException>()
            .having((error) => error.cause, 'cause', isA<SocketException>())
            .having((error) => error.url, 'url', isNotNull),
      ),
    );
  });

  test('another repository is a matter of one value', () {
    const site = FdroidSite(
      search: 'https://search.example.test/',
      site: 'https://example.test/',
      language: 'uk',
    );

    expect(
      site.packageUrl('a.b').toString(),
      'https://example.test/uk/packages/a.b/',
    );
    expect(site.searchUrl('x').queryParameters['lang'], 'uk');
  });
}
