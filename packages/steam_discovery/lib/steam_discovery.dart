/// Finds Steam clients on the local network.
///
/// Steam broadcasts on UDP 27036 while it is running, and answers a discovery
/// datagram with its hostname and what it offers. This package turns that into
/// bytes and back ([SteamDiscovery]); opening the socket and broadcasting is
/// the caller's job, so the parsing is testable without a network.
///
/// The protocol is not published by Valve. It follows
/// [ihslib](https://github.com/mariotaku/ihslib), a working implementation —
/// which is where every field number here comes from, since a host only
/// broadcasts while Steam is up and there was none to capture.
library;

export 'src/discovery.dart';
