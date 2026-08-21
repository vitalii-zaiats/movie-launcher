/// One built APK of one app.
///
/// An app publishes several of these per version — F-Droid builds a separate
/// APK per processor architecture — so a version number alone does not say
/// what to download. [abis] is the part that does.
class FdroidRelease {
  const FdroidRelease({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    this.abis = const [],
    this.sizeLabel,
    this.minAndroid,
    this.suggested = false,
  });

  /// What the app calls this version — `3.7.1`.
  final String versionName;

  /// What Android compares — `13070108`. Higher is newer, and for a
  /// multi-architecture build the last digits also encode which architecture,
  /// so the highest code is not necessarily the one this box can run.
  final int versionCode;

  final String apkUrl;

  /// Architectures this build carries, e.g. `['arm64-v8a']`. Empty means the
  /// APK holds no native code and runs anywhere.
  final List<String> abis;

  /// As the catalogue prints it — `47 MiB`. Kept as text on purpose: the exact
  /// byte count arrives with the download, and a rounded figure re-derived
  /// from this one would only ever disagree with it.
  final String? sizeLabel;

  /// `4.2` from "requires Android 4.2 or newer". A version string rather than
  /// an API level, because that is what the page carries.
  final String? minAndroid;

  /// The build the catalogue itself would offer. Frequently the wrong
  /// architecture for any given box — it is a single choice for every device
  /// there is.
  final bool suggested;

  /// Whether this APK holds no native code, and so runs on any box.
  bool get isUniversal => abis.isEmpty;

  /// Whether a box reporting [deviceAbis] can run it.
  bool runsOn(List<String> deviceAbis) =>
      isUniversal || abis.any(deviceAbis.contains);

  @override
  bool operator ==(Object other) =>
      other is FdroidRelease &&
      other.versionCode == versionCode &&
      other.apkUrl == apkUrl;

  @override
  int get hashCode => Object.hash(versionCode, apkUrl);

  @override
  String toString() =>
      'FdroidRelease($versionName/$versionCode${abis.isEmpty ? '' : ' $abis'})';
}
