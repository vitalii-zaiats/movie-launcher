/// Who the client says it is.
///
/// The stream API wants an `x-device` header that is not a name but five
/// numbers joined by semicolons, and an `x-device-id` that is a UUID the client
/// invents for itself and never registers anywhere. Both are what stands in for
/// an account on the free channels.
class SweetDevice {
  const SweetDevice({
    required this.uuid,
    this.versionCode = 1,
    this.type = webBrowser,
    this.subType = macOs,
    this.application = player,
    this.version = '9.0.24',
  });

  /// Invented once and then kept. Two different UUIDs are two different
  /// devices as far as the service is concerned, and a new one per launch
  /// would look like a fleet of boxes.
  final String uuid;

  final int versionCode;

  /// `DT_Web_Browser`. The only value seen in captured traffic — what an
  /// Android TV build of their own app sends is not known, and guessing at a
  /// number here would be guessing at whether the stream opens at all.
  static const webBrowser = 22;

  /// `DST_MACOS`.
  static const macOs = 39;

  /// `AT_SWEET_TV_Player`.
  static const player = 2;

  final int type;
  final int subType;
  final int application;
  final String version;

  /// `1;22;39;2;9.0.24`
  String get header => '$versionCode;$type;$subType;$application;$version';

  @override
  String toString() => 'SweetDevice($header, $uuid)';
}
