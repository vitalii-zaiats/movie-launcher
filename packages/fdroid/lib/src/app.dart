/// One app as the catalogue lists it.
///
/// What a search returns: enough to draw a row and to ask for the rest. The
/// builds live in [FdroidPackage], which is a second request.
class FdroidApp {
  const FdroidApp({
    required this.packageName,
    required this.name,
    this.summary = '',
    this.license,
    this.iconUrl,
  });

  /// `org.videolan.vlc`. The identity — everything else is decoration, and two
  /// apps may well share a name.
  final String packageName;

  final String name;

  /// One line. The catalogue keeps it short by policy, so it fits a row.
  final String summary;

  /// SPDX id, e.g. `GPL-3.0-only`. Absent on the odd entry.
  final String? license;

  /// Served from a mirror rather than from `f-droid.org` — the catalogue picks
  /// one per entry, so this is not a URL to build by hand.
  final String? iconUrl;

  @override
  bool operator ==(Object other) =>
      other is FdroidApp &&
      other.packageName == packageName &&
      other.name == name &&
      other.summary == summary &&
      other.license == license &&
      other.iconUrl == iconUrl;

  @override
  int get hashCode => Object.hash(packageName, name, summary, license, iconUrl);

  @override
  String toString() => 'FdroidApp($packageName)';
}
