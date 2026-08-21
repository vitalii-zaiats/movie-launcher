/// A small FTP server for handing files to a box over the local network.
///
/// FTP because of what is on the other end: every desktop file manager speaks
/// it already, and a phone is one free app away. Nothing is installed on the
/// sending side and nothing goes through anybody's server.
///
/// It serves exactly one directory, refuses anonymous access, and is meant to
/// be switched on for a transfer and off again.
library;

export 'src/listing.dart' show listingLine;
export 'src/paths.dart';
export 'src/server.dart';
