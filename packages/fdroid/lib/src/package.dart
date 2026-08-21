import 'release.dart';

/// Every build the catalogue holds of one app.
class FdroidPackage {
  const FdroidPackage({required this.packageName, required this.releases});

  final String packageName;

  /// Newest first, as the page lists them.
  final List<FdroidRelease> releases;

  /// The build the catalogue itself marks as suggested, if any.
  FdroidRelease? get suggested {
    for (final release in releases) {
      if (release.suggested) return release;
    }
    return null;
  }

  /// The build to install on a box reporting [deviceAbis], newest first.
  ///
  /// Not the suggested one, and not simply the highest version code. F-Droid
  /// suggests a single build for every device there is — for VLC that is the
  /// x86_64 one, which a television box will refuse to install. Android hands
  /// over its architectures best-first, so the first one with a build wins,
  /// and among that architecture's builds the newest does.
  ///
  /// An APK with no native code runs anywhere, so it is always a candidate —
  /// but it comes last, since an app that ships both means the native build to
  /// be preferred.
  FdroidRelease? bestFor(List<String> deviceAbis) {
    for (final abi in deviceAbis) {
      final match = _newest(
        releases.where((release) => release.abis.contains(abi)),
      );
      if (match != null) return match;
    }
    return _newest(releases.where((release) => release.isUniversal));
  }

  static FdroidRelease? _newest(Iterable<FdroidRelease> candidates) {
    FdroidRelease? best;
    for (final release in candidates) {
      if (best == null || release.versionCode > best.versionCode) {
        best = release;
      }
    }
    return best;
  }

  @override
  String toString() =>
      'FdroidPackage($packageName, ${releases.length} releases)';
}
