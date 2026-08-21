/// Reads the F-Droid catalogue: search results and an app's builds.
///
/// Parsing is pure string work ([parseSearch], [parsePackage]); fetching is the
/// caller's, through the [FdroidFetcher] an [FdroidClient] is built with. Same
/// shape as `iptv` and `ashdi_finder`, and for the same reason.
///
/// Installing is not this package's business either — it hands back an APK URL
/// and the architectures it holds, and the platform takes it from there.
library;

export 'src/app.dart';
export 'src/client.dart';
export 'src/package.dart';
export 'src/parser.dart' show parsePackage, parseSearch;
export 'src/release.dart';
