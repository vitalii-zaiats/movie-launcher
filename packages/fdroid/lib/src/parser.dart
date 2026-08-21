/// Reads the catalogue's own pages.
///
/// F-Droid publishes no JSON search, and its index is a 57 MB file — three
/// orders of magnitude more than a box needs to answer one query. What it does
/// publish is a search page and a page per app, both generated from that index
/// and both small. So these parse HTML, the way `ashdi_finder` does, and every
/// pattern below matches a captured page under `test/fixtures/`.
///
/// The markup is machine-written and has been stable for years, but it is
/// still somebody's web page: a parser that finds nothing returns nothing
/// rather than throwing, so a redesign upstream degrades to an empty result
/// instead of a crash.
library;

import 'app.dart';
import 'package.dart';
import 'release.dart';

/// Apps listed on a search results page.
List<FdroidApp> parseSearch(String html) {
  final apps = <FdroidApp>[];

  for (final entry in html.split('<a class="package-header"').skip(1)) {
    final package = _package.firstMatch(entry)?.group(1);
    if (package == null) continue;

    apps.add(
      FdroidApp(
        packageName: package,
        name: _text(_name.firstMatch(entry)?.group(1)) ?? package,
        summary: _text(_summary.firstMatch(entry)?.group(1)) ?? '',
        license: _text(_license.firstMatch(entry)?.group(1)),
        iconUrl: _icon.firstMatch(entry)?.group(1),
      ),
    );
  }

  return apps;
}

/// Builds listed on one app's page.
///
/// Returns `null` when the page holds no builds at all — a package that does
/// not exist answers with a page, not a 404.
FdroidPackage? parsePackage(String html) {
  final releases = <FdroidRelease>[];
  String? package;

  for (final block in html.split('<li class="package-version"').skip(1)) {
    final version = _version.firstMatch(block);
    final apk = _apk.firstMatch(block)?.group(1);
    if (version == null || apk == null) continue;

    // `…/repo/org.videolan.vlc_13070108.apk` — the file name is the only place
    // on the page that spells the package id out.
    package ??= _fromApkName.firstMatch(apk)?.group(1);

    releases.add(
      FdroidRelease(
        versionName: version.group(1)!.trim(),
        versionCode: int.parse(version.group(2)!),
        apkUrl: apk,
        abis: [
          for (final abi in _nativecode.allMatches(block)) abi.group(1)!.trim(),
        ],
        sizeLabel: _size.firstMatch(block)?.group(1),
        minAndroid: _requires.firstMatch(block)?.group(1),
        suggested: block.contains('suggested-badge'),
      ),
    );
  }

  if (package == null || releases.isEmpty) return null;
  return FdroidPackage(packageName: package, releases: releases);
}

final _package = RegExp(r'href="[^"]*/packages/([A-Za-z0-9_.]+)/?"');
final _icon = RegExp(r'class="package-icon" src="([^"]+)"');
final _name = RegExp(r'class="package-name">\s*(.*?)\s*</h4>', dotAll: true);
final _summary = RegExp(r'class="package-summary">(.*?)</span>', dotAll: true);
final _license = RegExp(r'class="package-license">(.*?)</span>', dotAll: true);

final _version = RegExp(r'<b>Version\s+(.*?)</b>\s*\((\d+)\)');
final _nativecode = RegExp(r'class="package-nativecode">([^<]+)</code>');
final _requires = RegExp(r'requires Android\s+([^\s<]+)\s+or newer');
final _apk = RegExp(r'href="(https?://[^"]+\.apk)"');
final _fromApkName = RegExp(r'/([A-Za-z0-9_.]+)_\d+\.apk$');

/// The size sits loose between the download link and the signature link, which
/// is the only reason it needs anchoring to `</b>` at all.
final _size = RegExp(r'</b>\s*([\d.]+\s*[KMG]iB)');

/// Turns the handful of entities the catalogue emits back into text.
String? _text(String? raw) {
  if (raw == null) return null;

  final unescaped = raw
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#124;', '|')
      .replaceAllMapped(
        RegExp(r'&#(\d+);'),
        (match) => String.fromCharCode(int.parse(match.group(1)!)),
      )
      // Last: an escaped ampersand must not be re-read as the start of
      // another entity.
      .replaceAll('&amp;', '&');

  // Names and summaries arrive wrapped across lines by the template.
  return unescaped.replaceAll(RegExp(r'\s+'), ' ').trim();
}
