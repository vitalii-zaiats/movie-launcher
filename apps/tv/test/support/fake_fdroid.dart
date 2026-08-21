import 'package:fdroid/fdroid.dart';

/// A catalogue that answers from canned pages and remembers what it was asked.
///
/// The pages are the ones captured under `packages/fdroid/test/fixtures/`,
/// trimmed to what these tests read — the parser has its own tests against the
/// full captures, and copying 60 KB of somebody's HTML into this app would only
/// mean two places to keep in step.
class FakeCatalogue {
  final List<Uri> asked = [];

  /// Delays every answer, so a test can watch a slow query lose a race.
  Duration latency = Duration.zero;

  /// Makes the next search come back with nothing.
  bool emptyNext = false;

  Future<String> call(Uri url) async {
    asked.add(url);

    // Both read before the delay: what a request answers is decided when it is
    // made, not when it lands. Otherwise a slow request would pick up a flag
    // set for the one that overtook it.
    final empty = emptyNext;
    emptyNext = false;
    final wait = latency;

    if (wait > Duration.zero) await Future<void>.delayed(wait);

    if (url.host.startsWith('search')) return empty ? _emptySearch : _search;
    if (url.path.contains('org.videolan.vlc')) return _vlc;
    if (url.path.contains('org.billthefarmer.shorty')) return _shorty;
    return '<html><body>Page not found</body></html>';
  }
}

const _search = '''
<a class="package-header" href="https://f-droid.org/en/packages/org.videolan.vlc">
  <img class="package-icon" src="https://mirror.test/vlc.png" />
  <div class="package-info">
    <h4 class="package-name">
      VLC
    </h4>
    <div class="package-desc">
      <span class="package-summary">Plays any file</span><span class="package-license">GPL-3.0-only</span>
    </div>
  </div>
</a>
<a class="package-header" href="https://f-droid.org/en/packages/org.billthefarmer.shorty">
  <img class="package-icon" src="https://mirror.test/shorty.png" />
  <div class="package-info">
    <h4 class="package-name">
      Shorty
    </h4>
    <div class="package-desc">
      <span class="package-summary">Shortcuts for VLC</span><span class="package-license">GPL-3.0-only</span>
    </div>
  </div>
</a>
''';

const _emptySearch = '''
<html><body>
It looks like F-Droid does not have any apps matching your search string
</body></html>
''';

/// One version, four architectures — the shape that makes the suggested build
/// the wrong one on a television box.
const _vlc = '''
<ul class="package-versions-list">
<li class="package-version" id="latest">
  <div class="package-version-header"><b>Version 3.7.1</b> (13070108)
    <span class="suggested-badge">suggested</span></div>
  <p class="package-version-nativecode"><code class="package-nativecode">x86_64</code></p>
  <p class="package-version-requirement">This version requires Android 4.2 or newer.</p>
  <p class="package-version-download"><b><a href="https://f-droid.org/repo/org.videolan.vlc_13070108.apk">Download APK</a></b> 47 MiB</p>
</li>
<li class="package-version" >
  <div class="package-version-header"><b>Version 3.7.1</b> (13070106)</div>
  <p class="package-version-nativecode"><code class="package-nativecode">arm64-v8a</code></p>
  <p class="package-version-requirement">This version requires Android 4.2 or newer.</p>
  <p class="package-version-download"><b><a href="https://f-droid.org/repo/org.videolan.vlc_13070106.apk">Download APK</a></b> 44 MiB</p>
</li>
</ul>
''';

const _shorty = '''
<ul class="package-versions-list">
<li class="package-version" id="latest">
  <div class="package-version-header"><b>Version 1.16</b> (116)
    <span class="suggested-badge">suggested</span></div>
  <p class="package-version-nativecode"></p>
  <p class="package-version-requirement">This version requires Android 4.0 or newer.</p>
  <p class="package-version-download"><b><a href="https://f-droid.org/repo/org.billthefarmer.shorty_116.apk">Download APK</a></b> 123 KiB</p>
</li>
</ul>
''';

/// The app a search result stands for, for tests that start past the search.
const vlcApp = FdroidApp(
  packageName: 'org.videolan.vlc',
  name: 'VLC',
  summary: 'Plays any file',
  license: 'GPL-3.0-only',
);
