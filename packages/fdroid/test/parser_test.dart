import 'dart:io';

import 'package:fdroid/fdroid.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  group('search results', () {
    late List<FdroidApp> apps;

    setUp(() => apps = parseSearch(fixture('search-vlc.html')));

    test('reads every entry on the page', () {
      expect(apps, isNotEmpty);
      expect(apps.map((app) => app.packageName), contains('org.videolan.vlc'));
    });

    test('carries what a row needs to draw itself', () {
      final vlc = apps.firstWhere(
        (app) => app.packageName == 'org.videolan.vlc',
      );

      expect(vlc.name, 'VLC');
      expect(
        vlc.summary,
        'The best video and music player. Fast and “just works”, plays any file',
      );
      expect(vlc.license, 'GPL-3.0-only');
      expect(vlc.iconUrl, startsWith('https://'));
    });

    test('a name is never empty, whatever the page says', () {
      for (final app in apps) {
        expect(app.name, isNotEmpty, reason: app.packageName);
      }
    });

    test('an unwrapped name has no template whitespace left in it', () {
      for (final app in apps) {
        expect(app.name, isNot(matches(RegExp(r'^\s|\s$|\n'))));
      }
    });

    test('nothing found is an empty list, not a failure', () {
      expect(parseSearch(fixture('search-empty.html')), isEmpty);
    });

    test('a page it cannot make sense of yields nothing', () {
      expect(parseSearch('<html><body>Gone fishing</body></html>'), isEmpty);
    });
  });

  group('an app with a build per architecture', () {
    late FdroidPackage package;

    setUp(() => package = parsePackage(fixture('package-vlc.html'))!);

    test('finds the package id in the APK file name', () {
      expect(package.packageName, 'org.videolan.vlc');
    });

    test('reads a build per architecture, newest first', () {
      expect(package.releases.length, greaterThanOrEqualTo(4));

      final first = package.releases.first;
      expect(first.versionName, '3.7.1');
      expect(first.versionCode, 13070108);
      expect(first.abis, ['x86_64']);
      expect(first.apkUrl, endsWith('org.videolan.vlc_13070108.apk'));
      expect(first.sizeLabel, '47 MiB');
      expect(first.minAndroid, '4.2');
      expect(first.suggested, isTrue);
    });

    test('every architecture the app builds for is represented', () {
      expect(
        package.releases.expand((release) => release.abis).toSet(),
        containsAll(['arm64-v8a', 'armeabi-v7a', 'x86', 'x86_64']),
      );
    });

    test('picks the build the box can actually run', () {
      final chosen = package.bestFor(['arm64-v8a', 'armeabi-v7a', 'armeabi']);

      expect(chosen?.abis, ['arm64-v8a']);
      expect(
        chosen?.versionCode,
        isNot(package.suggested?.versionCode),
        reason: 'the suggested build is x86_64 — a box would refuse it',
      );
    });

    test('falls back to the next architecture the box lists', () {
      // A 32-bit box: nothing it lists first has a build here.
      final chosen = package.bestFor(['armeabi-v7a', 'armeabi']);

      expect(chosen?.abis, ['armeabi-v7a']);
    });

    test('a box with no matching architecture gets nothing', () {
      expect(package.bestFor(['mips']), isNull);
    });

    test('among one architecture the newest build wins', () {
      final chosen = package.bestFor(['arm64-v8a']);
      final sameAbi = package.releases
          .where((release) => release.abis.contains('arm64-v8a'))
          .map((release) => release.versionCode);

      expect(chosen!.versionCode, sameAbi.reduce((a, b) => a > b ? a : b));
    });
  });

  group('an app with no native code', () {
    late FdroidPackage package;

    setUp(() => package = parsePackage(fixture('package-shorty.html'))!);

    test('lists no architectures', () {
      expect(package.releases.first.abis, isEmpty);
      expect(package.releases.first.isUniversal, isTrue);
    });

    test('runs on whatever the box is', () {
      expect(package.bestFor(['arm64-v8a', 'armeabi-v7a'])?.versionCode, 116);
      expect(package.bestFor(['x86_64'])?.versionCode, 116);
    });

    test('still carries a size and a floor', () {
      expect(package.releases.first.sizeLabel, '123 KiB');
      expect(package.releases.first.minAndroid, '4.0');
    });
  });

  test('a page with no builds is not a package', () {
    expect(parsePackage('<html><body>404</body></html>'), isNull);
  });
}
