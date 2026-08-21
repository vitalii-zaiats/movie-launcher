import 'dart:io';
import 'dart:math';

import 'package:ftp_server/ftp_server.dart';

/// Where to point a client, once the server is up.
class FtpAddress {
  const FtpAddress({
    required this.host,
    required this.port,
    required this.username,
    required this.password,
  });

  final String host;
  final int port;
  final String username;
  final String password;

  /// `ftp://192.168.1.50:2121` — what to type into a file manager.
  String get url => 'ftp://$host:$port';
}

/// The launcher's side of handing files to the box.
///
/// Off unless somebody switches it on, and the password changes every time it
/// starts: this opens a writable door onto the box's storage for anybody on the
/// network, and a door like that should not stay open by accident or keep the
/// same key for months.
class FtpService {
  FtpService({this.port = 2121});

  final int port;

  FtpServer? _server;
  FtpAddress? _address;

  bool get isRunning => _server?.isRunning ?? false;

  /// Where to connect, while it is running.
  FtpAddress? get address => _address;

  /// What a client signs in as. Not a name anybody has to remember — it is on
  /// the screen next to the address.
  static const username = 'kino';

  /// Starts sharing [root].
  ///
  /// Returns `null` when the port is already taken, which on a box usually
  /// means another file-transfer app is running.
  Future<FtpAddress?> start(Directory root) async {
    if (isRunning) return _address;

    final host = await lanAddress();
    if (host == null) return null;

    final password = _code();
    final server = FtpServer(
      root: root,
      credentials: FtpCredentials(username: username, password: password),
      port: port,
    );

    try {
      await server.start();
    } on SocketException {
      return null;
    }

    _server = server;
    return _address = FtpAddress(
      host: host,
      port: server.boundPort,
      username: username,
      password: password,
    );
  }

  Future<void> stop() async {
    await _server?.stop();
    _server = null;
    _address = null;
  }

  /// This box's address on the local network.
  ///
  /// The first ordinary IPv4 one. Loopback is no use to anybody else, and a
  /// link-local `169.254.x` address means the box never got a lease — showing
  /// it would send somebody to a number that cannot answer.
  static Future<String?> lanAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );

      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          if (address.address.startsWith('169.254.')) continue;
          return address.address;
        }
      }
    } on OSError {
      // No network at all.
    }
    return null;
  }

  /// Six digits — long enough not to be guessed in the minutes this is open,
  /// short enough to read off a television and type on a phone.
  static String _code() =>
      Random.secure().nextInt(900000).toString().padLeft(6, '0');
}
