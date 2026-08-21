import 'dart:async';
import 'dart:io';

import 'package:steam_discovery/steam_discovery.dart';

/// Scans the local network for Steam hosts and prints what answers.
///
/// The package itself opens no socket, so this is both the example of how to
/// drive it and the way to check the protocol against a real Steam client:
/// start Steam on a machine on the same network and run
///
/// ```
/// dart run steam_discovery:scan
/// ```
///
/// Nothing found means nothing answered — Steam has to be *running*, not just
/// installed, and a host asleep or on another subnet will not reply.
Future<void> main(List<String> args) async {
  const discovery = SteamDiscovery(clientId: 0x4b494e4f53545241);
  final seconds = args.isEmpty ? 5 : int.tryParse(args.first) ?? 5;

  final socket = await RawDatagramSocket.bind(
    InternetAddress.anyIPv4,
    SteamDiscovery.port,
    reuseAddress: true,
    reusePort: true,
  );
  socket.broadcastEnabled = true;

  final found = <int, SteamHost>{};

  socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final datagram = socket.receive();
    if (datagram == null) return;

    final host = discovery.readStatus(
      datagram.data,
      from: datagram.address.address,
    );
    if (host == null) return;

    if (found.containsKey(host.clientId)) return;
    found[host.clientId] = host;

    stdout.writeln('${host.hostname}  ${host.address}');
    stdout.writeln('  streams games: ${host.streamsGames}');
    stdout.writeln('  port: ${host.connectPort}');
    stdout.writeln('  screen locked: ${host.screenLocked}');
    stdout.writeln('  games running: ${host.gamesRunning}');
  });

  stdout.writeln('broadcasting on :${SteamDiscovery.port} for ${seconds}s…');
  socket.send(
    discovery.discoveryRequest(),
    InternetAddress('255.255.255.255'),
    SteamDiscovery.port,
  );

  await Future<void>.delayed(Duration(seconds: seconds));
  socket.close();

  stdout.writeln(
    found.isEmpty
        ? 'nothing answered — is Steam actually running on that machine?'
        : '${found.length} host(s)',
  );
}
