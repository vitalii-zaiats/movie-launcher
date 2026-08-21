import 'dart:async';
import 'dart:io';

import 'package:steam_discovery/steam_discovery.dart';

import '../platform/box.dart';
import '../platform/box_for_platform.dart';

/// Looks for Steam machines on the local network.
///
/// The socket lives here rather than in the package, which is what keeps the
/// protocol testable without a network. What this adds on top is the part that
/// is specific to a television box: a multicast lock, without which Android
/// drops the very broadcast being waited for.
class SteamScanner {
  SteamScanner({required this.clientId, Box? box}) : _box = box ?? platformBox;

  final int clientId;
  final Box _box;

  /// How long to listen. Steam answers in well under a second on a quiet
  /// network; the rest is for one that is not.
  static const window = Duration(seconds: 3);

  /// Broadcasts once and collects whoever answers.
  ///
  /// Returns an empty list rather than throwing when the network refuses the
  /// socket outright — a box on a locked-down network is a reason to show
  /// nothing, not to break the screen it is on.
  Future<List<SteamHost>> scan({Duration timeout = window}) async {
    final discovery = SteamDiscovery(clientId: clientId);
    final found = <int, SteamHost>{};

    // Android hands broadcast and multicast datagrams to an app only while
    // something holds this lock. Without it the scan is silent on Wi-Fi and
    // works over Ethernet, which is the kind of difference that looks like a
    // protocol bug for a whole evening.
    await _box.holdMulticast();

    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        SteamDiscovery.port,
        reuseAddress: true,
        reusePort: true,
      );
      socket.broadcastEnabled = true;

      final done = Completer<void>();
      socket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          final datagram = socket?.receive();
          if (datagram == null) return;

          final host = discovery.readStatus(
            datagram.data,
            from: datagram.address.address,
          );
          // Keyed by client id: one machine on both Wi-Fi and Ethernet answers
          // twice, from two addresses, and is still one machine.
          if (host != null) found.putIfAbsent(host.clientId, () => host);
        },
        onError: (_) {},
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );

      socket.send(
        discovery.discoveryRequest(),
        InternetAddress('255.255.255.255'),
        SteamDiscovery.port,
      );

      await Future.any([done.future, Future<void>.delayed(timeout)]);
    } on SocketException {
      // Another app already holds the port, or the network is gone.
    } finally {
      socket?.close();
      await _box.releaseMulticast();
    }

    return found.values.toList();
  }
}
