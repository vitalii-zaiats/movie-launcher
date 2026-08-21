/// sweet.tv's free channels: the list, what is on, and a playable stream.
///
/// No account and no login — a UUID the caller invents stands in for one, which
/// is all the free tier asks for. Performing the requests is the caller's job,
/// through the [SweetTvTransport] a [SweetTvClient] is built with; the package
/// itself never touches a socket. Same shape as `kinostrain_api`, and for the
/// same reason.
///
/// What it does *not* do is pretend a stream URL is an address. `openStream`
/// hands back a lease with a session in it that goes stale in minutes — store
/// the channel id and ask again.
library;

export 'src/client.dart';
export 'src/device.dart';
export 'src/models.dart';
export 'src/transport.dart';
