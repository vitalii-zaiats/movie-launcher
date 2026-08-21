import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'listing.dart';
import 'paths.dart';

/// Who may connect.
class FtpCredentials {
  const FtpCredentials({required this.username, required this.password});

  final String username;
  final String password;

  bool accepts(String user, String pass) =>
      user == username && pass == password;
}

/// A small FTP server for putting files on the box over the local network.
///
/// FTP and not something better because of what is on the other end: every
/// desktop has a client built into its file manager, and a phone is one free
/// app away. Nothing has to be installed on the box's side of the transfer,
/// and nothing goes through anybody's server.
///
/// Deliberately not a general-purpose server. It serves one directory, speaks
/// only what a file manager needs, and it is meant to be switched on for a
/// transfer and off again — which is why [FtpCredentials] is required and
/// anonymous access does not exist.
class FtpServer {
  FtpServer({
    required this.root,
    required this.credentials,
    this.port = 2121,
    this.readOnly = false,
  });

  /// The one directory anything can reach. Everything below it is fair game;
  /// nothing above it is reachable at all.
  final Directory root;

  final FtpCredentials credentials;

  /// 2121 rather than 21: a port under 1024 needs root, which a launcher does
  /// not have and should not want.
  final int port;

  final bool readOnly;

  ServerSocket? _socket;
  final _sessions = <_Session>[];

  bool get isRunning => _socket != null;

  /// The port actually bound, which is [port] unless it was 0.
  int get boundPort => _socket?.port ?? port;

  /// Starts listening. Throws [SocketException] when the port is taken.
  Future<void> start() async {
    if (_socket != null) return;

    if (!root.existsSync()) root.createSync(recursive: true);

    final socket = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _socket = socket;

    socket.listen((client) {
      final session = _Session(this, client);
      _sessions.add(session);
      unawaited(session.run().whenComplete(() => _sessions.remove(session)));
    });
  }

  /// Stops listening and drops every connection.
  ///
  /// A transfer in flight dies with it. That is the honest behaviour for a
  /// switch somebody just turned off — the alternative is a server that says
  /// it is off while a stranger is still uploading.
  Future<void> stop() async {
    final socket = _socket;
    _socket = null;
    await socket?.close();

    for (final session in [..._sessions]) {
      await session.close();
    }
    _sessions.clear();
  }
}

/// One client, from greeting to goodbye.
class _Session {
  _Session(this._server, this._control) : _paths = FtpPaths(_server.root);

  final FtpServer _server;
  final Socket _control;
  final FtpPaths _paths;

  String? _user;
  bool _signedIn = false;

  /// Where the data connection is waiting, between `PASV` and the transfer.
  ServerSocket? _passive;

  /// Set by `RNFR`, spent by `RNTO`.
  String? _renameFrom;

  Future<void> run() async {
    _say('220 Kinostrain');

    try {
      // Commands are lines; a long path can arrive split across packets, so
      // the stream is reassembled rather than read datagram-style.
      final lines = utf8.decoder.bind(_control).transform(const LineSplitter());

      await for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;

        final space = trimmed.indexOf(' ');
        final verb = (space < 0 ? trimmed : trimmed.substring(0, space))
            .toUpperCase();
        final argument = space < 0 ? '' : trimmed.substring(space + 1);

        final done = await _handle(verb, argument);
        if (done) break;
      }
    } on SocketException {
      // The client vanished. Nothing to say and nobody to say it to.
    } finally {
      await close();
    }
  }

  Future<void> close() async {
    await _passive?.close();
    _passive = null;
    try {
      await _control.close();
    } on SocketException {
      // Already gone.
    }
  }

  void _say(String line) {
    try {
      _control.write('$line\r\n');
    } on StateError {
      // Written to a socket the client already dropped.
    }
  }

  /// Answers one command. `true` means the conversation is over.
  Future<bool> _handle(String verb, String argument) async {
    // Everything except the handful below needs a signed-in client. Checking
    // once here beats remembering to check in fifteen places.
    const open = {'USER', 'PASS', 'QUIT', 'FEAT', 'SYST', 'NOOP', 'OPTS'};
    if (!_signedIn && !open.contains(verb)) {
      _say('530 Not logged in');
      return false;
    }

    switch (verb) {
      case 'USER':
        _user = argument;
        _signedIn = false;
        _say('331 Password required');

      case 'PASS':
        if (_server.credentials.accepts(_user ?? '', argument)) {
          _signedIn = true;
          _say('230 Logged in');
        } else {
          _signedIn = false;
          _say('530 Wrong user or password');
        }

      case 'QUIT':
        _say('221 Bye');
        return true;

      case 'SYST':
        _say('215 UNIX Type: L8');

      case 'FEAT':
        _say('211-Features:');
        _say(' UTF8');
        _say(' SIZE');
        _say(' MDTM');
        _say('211 End');

      case 'OPTS':
        _say(
          argument.toUpperCase() == 'UTF8 ON'
              ? '200 Always UTF-8'
              : '501 Unknown option',
        );

      case 'NOOP':
        _say('200 Still here');

      case 'TYPE':
        // Binary either way: this serves films and APKs, and a line-ending
        // translation would corrupt every one of them.
        _say('200 Binary');

      case 'PWD' || 'XPWD':
        _say('257 "${_paths.cwd}"');

      case 'CWD':
        _changeDirectory(argument);

      case 'CDUP':
        _changeDirectory('..');

      case 'PASV':
        await _openPassive();

      case 'EPSV':
        await _openPassive(extended: true);

      case 'LIST':
        await _list(argument, long: true);

      case 'NLST':
        await _list(argument, long: false);

      case 'SIZE':
        _size(argument);

      case 'MDTM':
        _modified(argument);

      case 'RETR':
        await _send(argument);

      case 'STOR' || 'APPE':
        await _receive(argument, append: verb == 'APPE');

      case 'DELE':
        _delete(argument);

      case 'MKD' || 'XMKD':
        _makeDirectory(argument);

      case 'RMD' || 'XRMD':
        _removeDirectory(argument);

      case 'RNFR':
        _renameFrom = _paths.resolve(argument);
        _say(
          _renameFrom != null && _exists(_renameFrom!)
              ? '350 Ready'
              : '550 No such file',
        );

      case 'RNTO':
        _renameTo(argument);

      default:
        _say('502 Not implemented');
    }

    return false;
  }

  void _changeDirectory(String argument) {
    final path = _paths.resolve(argument);
    if (path == null || !Directory(path).existsSync()) {
      _say('550 No such directory');
      return;
    }
    _paths.cwd = _paths.virtual(argument);
    _say('250 Directory changed');
  }

  /// Opens the port the data connection will arrive on.
  ///
  /// Passive only: in active mode the server dials back to the client, which
  /// on a home network means dialling into whatever NAT and firewall sit
  /// between them. Every client made this year prefers passive anyway.
  Future<void> _openPassive({bool extended = false}) async {
    await _passive?.close();
    final socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    _passive = socket;

    if (extended) {
      _say('229 Entering Extended Passive Mode (|||${socket.port}|)');
      return;
    }

    // The address is this end of the *control* connection, not whatever the
    // interface list happens to say first: a box with several interfaces would
    // otherwise send the client to one it cannot reach.
    final host = _control.address.address.split('.');
    final high = socket.port >> 8;
    final low = socket.port & 0xff;
    _say('227 Entering Passive Mode (${host.join(',')},$high,$low)');
  }

  /// The connection a transfer runs over, or `null` when the client never
  /// asked for one.
  Future<Socket?> _data() async {
    final waiting = _passive;
    if (waiting == null) {
      _say('425 Use PASV first');
      return null;
    }

    try {
      // A client that asked for a port and then walked away must not hold the
      // session open for ever.
      return await waiting.first.timeout(const Duration(seconds: 30));
    } on TimeoutException {
      _say('425 No data connection');
      return null;
    } finally {
      await waiting.close();
      _passive = null;
    }
  }

  Future<void> _list(String argument, {required bool long}) async {
    // Clients pass `ls` flags here — `LIST -la` — and they are not paths.
    final cleaned = argument.startsWith('-') ? '' : argument;
    final path = _paths.resolve(cleaned);
    if (path == null) {
      _say('550 Not allowed');
      return;
    }

    final directory = Directory(path);
    if (!directory.existsSync()) {
      _say('550 No such directory');
      return;
    }

    _say('150 Here it comes');
    final data = await _data();
    if (data == null) return;

    final now = DateTime.now();
    for (final entity in directory.listSync()) {
      data.write(
        long
            ? '${listingLine(entity, now: now)}\r\n'
            : '${entity.path.split('/').last}\r\n',
      );
    }

    await data.flush();
    await data.close();
    _say('226 Done');
  }

  Future<void> _send(String argument) async {
    final path = _paths.resolve(argument);
    if (path == null || !File(path).existsSync()) {
      _say('550 No such file');
      return;
    }

    _say('150 Sending');
    final data = await _data();
    if (data == null) return;

    try {
      await File(path).openRead().pipe(data);
      _say('226 Sent');
    } on FileSystemException {
      _say('451 Could not read it');
      await data.close();
    }
  }

  Future<void> _receive(String argument, {required bool append}) async {
    if (_server.readOnly) {
      _say('550 Read only');
      return;
    }

    final path = _paths.resolve(argument);
    if (path == null) {
      _say('550 Not allowed');
      return;
    }

    _say('150 Ready');
    final data = await _data();
    if (data == null) return;

    final sink = File(
      path,
    ).openWrite(mode: append ? FileMode.append : FileMode.write);
    try {
      // `addStream` rather than `pipe`: a file sink takes `List<int>` and a
      // socket hands out `Uint8List`, and the two do not line up as consumer
      // and stream.
      await sink.addStream(data);
      await sink.flush();
      await sink.close();
      _say('226 Stored');
    } on FileSystemException {
      await sink.close();
      _say('451 Could not write it');
    }
  }

  void _size(String argument) {
    final path = _paths.resolve(argument);
    final file = path == null ? null : File(path);
    if (file == null || !file.existsSync()) {
      _say('550 No such file');
      return;
    }
    _say('213 ${file.lengthSync()}');
  }

  void _modified(String argument) {
    final path = _paths.resolve(argument);
    if (path == null || !_exists(path)) {
      _say('550 No such file');
      return;
    }
    final at = File(path).statSync().modified.toUtc();
    _say(
      '213 ${at.year}${_two(at.month)}${_two(at.day)}'
      '${_two(at.hour)}${_two(at.minute)}${_two(at.second)}',
    );
  }

  void _delete(String argument) {
    if (_server.readOnly) {
      _say('550 Read only');
      return;
    }
    final path = _paths.resolve(argument);
    if (path == null || !File(path).existsSync()) {
      _say('550 No such file');
      return;
    }
    File(path).deleteSync();
    _say('250 Deleted');
  }

  void _makeDirectory(String argument) {
    if (_server.readOnly) {
      _say('550 Read only');
      return;
    }
    final path = _paths.resolve(argument);
    if (path == null) {
      _say('550 Not allowed');
      return;
    }
    Directory(path).createSync(recursive: true);
    _say('257 "${_paths.virtual(argument)}" created');
  }

  void _removeDirectory(String argument) {
    if (_server.readOnly) {
      _say('550 Read only');
      return;
    }
    final path = _paths.resolve(argument);
    if (path == null || !Directory(path).existsSync()) {
      _say('550 No such directory');
      return;
    }
    // Never recursive: one wrong path from a client should not empty a drive.
    try {
      Directory(path).deleteSync();
      _say('250 Removed');
    } on FileSystemException {
      _say('550 Not empty');
    }
  }

  void _renameTo(String argument) {
    if (_server.readOnly) {
      _say('550 Read only');
      return;
    }

    final from = _renameFrom;
    _renameFrom = null;
    final to = _paths.resolve(argument);

    if (from == null || to == null || !_exists(from)) {
      _say('550 Could not rename');
      return;
    }

    try {
      if (Directory(from).existsSync()) {
        Directory(from).renameSync(to);
      } else {
        File(from).renameSync(to);
      }
      _say('250 Renamed');
    } on FileSystemException {
      _say('550 Could not rename');
    }
  }

  static bool _exists(String path) =>
      FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

  static String _two(int value) => value.toString().padLeft(2, '0');
}
