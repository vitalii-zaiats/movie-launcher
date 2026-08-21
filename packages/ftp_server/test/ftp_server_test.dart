import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ftp_server/ftp_server.dart';
import 'package:test/test.dart';

/// A client that speaks just enough FTP to check the server.
///
/// Written by hand rather than pulled in: these tests exist to prove the wire
/// behaviour, and a library that papers over a malformed reply would prove the
/// library instead.
class Client {
  Client(this._socket) : _lines = StreamQueue(_readLines(_socket));

  static Future<Client> connect(int port) async =>
      Client(await Socket.connect(InternetAddress.loopbackIPv4, port));

  final Socket _socket;
  final StreamQueue<String> _lines;

  static Stream<String> _readLines(Socket socket) =>
      utf8.decoder.bind(socket).transform(const LineSplitter());

  Future<String> read() => _lines.next;

  /// Writes a command without waiting for the reply — for the transfers, where
  /// the data connection has to be read while the control one is still talking.
  void command(String line) => _socket.write('$line\r\n');

  /// Sends a command and returns the final reply line.
  ///
  /// Multi-line replies (`211-…` through `211 End`) are read to the end, which
  /// is what a real client has to do to stay in step.
  Future<String> send(String command) async {
    _socket.write('$command\r\n');
    var line = await read();
    if (line.length > 3 && line[3] == '-') {
      final code = line.substring(0, 3);
      while (!line.startsWith('$code ')) {
        line = await read();
      }
    }
    return line;
  }

  /// `PASV`, then a connection to the port it named.
  Future<Socket> passive() async {
    final reply = await send('PASV');
    final numbers = RegExp(r'\((.+)\)').firstMatch(reply)!.group(1)!.split(',');
    final port = int.parse(numbers[4]) * 256 + int.parse(numbers[5]);
    return Socket.connect(InternetAddress.loopbackIPv4, port);
  }

  Future<void> signIn({String user = 'kino', String pass = 'secret'}) async {
    await send('USER $user');
    await send('PASS $pass');
  }

  Future<void> close() async {
    await _lines.cancel(immediate: true);
    _socket.destroy();
  }
}

/// The one bit of `package:async` these tests need, without the dependency.
class StreamQueue<T> {
  StreamQueue(Stream<T> stream) {
    _subscription = stream.listen(
      (value) {
        if (_waiting.isNotEmpty) {
          _waiting.removeAt(0).complete(value);
        } else {
          _buffered.add(value);
        }
      },
      onDone: () {
        for (final pending in _waiting) {
          pending.completeError(StateError('closed'));
        }
        _waiting.clear();
      },
    );
  }

  late final StreamSubscription<T> _subscription;
  final _buffered = <T>[];
  final _waiting = <Completer<T>>[];

  Future<T> get next {
    if (_buffered.isNotEmpty) return Future.value(_buffered.removeAt(0));
    final pending = Completer<T>();
    _waiting.add(pending);
    return pending.future.timeout(const Duration(seconds: 5));
  }

  Future<void> cancel({bool immediate = false}) => _subscription.cancel();
}

void main() {
  late Directory root;
  late FtpServer server;
  late Client client;

  Future<void> boot({bool readOnly = false}) async {
    root = Directory.systemTemp.createTempSync('ftp');
    server = FtpServer(
      root: root,
      credentials: const FtpCredentials(username: 'kino', password: 'secret'),
      // Port 0: the operating system picks a free one, so tests never collide
      // with each other or with anything already running.
      port: 0,
      readOnly: readOnly,
    );
    await server.start();
    client = await Client.connect(server.boundPort);
    expect(await client.read(), startsWith('220'));
  }

  tearDown(() async {
    await client.close();
    await server.stop();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  group('signing in', () {
    setUp(boot);

    test('asks for a password and takes the right one', () async {
      expect(await client.send('USER kino'), startsWith('331'));
      expect(await client.send('PASS secret'), startsWith('230'));
    });

    test('refuses the wrong one', () async {
      await client.send('USER kino');

      expect(await client.send('PASS guess'), startsWith('530'));
    });

    test('refuses a user it has never heard of', () async {
      await client.send('USER anonymous');

      expect(
        await client.send('PASS anything'),
        startsWith('530'),
        reason: 'anonymous access does not exist here',
      );
    });

    test('nothing works before signing in', () async {
      expect(await client.send('LIST'), startsWith('530'));
      expect(await client.send('PWD'), startsWith('530'));
      expect(await client.send('STOR x'), startsWith('530'));
    });

    test('but the greeting commands do', () async {
      expect(await client.send('SYST'), startsWith('215'));
      expect(await client.send('FEAT'), startsWith('211'));
      expect(await client.send('NOOP'), startsWith('200'));
    });
  });

  group('moving about', () {
    setUp(() async {
      await boot();
      await client.signIn();
      Directory('${root.path}/Movies/2026').createSync(recursive: true);
    });

    test('starts at the root', () async {
      expect(await client.send('PWD'), contains('"/"'));
    });

    test('walks in and back out', () async {
      expect(await client.send('CWD Movies'), startsWith('250'));
      expect(await client.send('PWD'), contains('"/Movies"'));

      expect(await client.send('CWD 2026'), startsWith('250'));
      expect(await client.send('PWD'), contains('"/Movies/2026"'));

      expect(await client.send('CDUP'), startsWith('250'));
      expect(await client.send('PWD'), contains('"/Movies"'));
    });

    test('a directory that is not there is refused', () async {
      expect(await client.send('CWD Nowhere'), startsWith('550'));
    });

    test('climbing past the root stays at the root', () async {
      await client.send('CWD ..');
      await client.send('CWD ../../..');

      expect(await client.send('PWD'), contains('"/"'));
    });
  });

  group('what it must never hand out', () {
    setUp(() async {
      await boot();
      await client.signIn();
      // A file next to the shared directory, which nothing may reach.
      File('${root.parent.path}/outside.txt').writeAsStringSync('secret');
    });

    tearDown(() {
      final outside = File('${root.parent.path}/outside.txt');
      if (outside.existsSync()) outside.deleteSync();
    });

    test('a path climbing out of the shared directory', () async {
      expect(await client.send('SIZE ../outside.txt'), startsWith('550'));
      expect(await client.send('RETR ../outside.txt'), startsWith('550'));
    });

    test('an absolute path into the rest of the drive', () async {
      expect(await client.send('RETR /etc/hosts'), startsWith('550'));
      expect(
        await client.send('CWD /etc'),
        startsWith('550'),
        reason: 'an absolute path is absolute inside the share, not the disk',
      );
    });

    test('a path with a climb buried in the middle', () async {
      Directory('${root.path}/Movies').createSync();

      expect(
        await client.send('RETR Movies/../../outside.txt'),
        startsWith('550'),
      );
    });
  });

  group('listing', () {
    setUp(() async {
      await boot();
      await client.signIn();
      File('${root.path}/film.mkv').writeAsStringSync('x' * 2048);
      Directory('${root.path}/Movies').createSync();
    });

    test('names a file and a directory in ls shape', () async {
      final data = await client.passive();
      client.command('LIST');
      final body = utf8.decode(
        await data.fold<List<int>>([], (a, b) => a..addAll(b)),
      );
      await client.read(); // 150
      await client.read(); // 226

      expect(body, contains('film.mkv'));
      expect(body, contains('Movies'));
      expect(
        body.split('\r\n').firstWhere((l) => l.contains('Movies')),
        startsWith('d'),
        reason: 'clients tell a directory by the first character',
      );
      expect(
        body.split('\r\n').firstWhere((l) => l.contains('film.mkv')),
        contains('2048'),
      );
    });

    test('ls flags are not treated as a path', () async {
      final socket = await client.passive();
      client.command('LIST -la');
      final body = utf8.decode(
        await socket.fold<List<int>>([], (a, b) => a..addAll(b)),
      );
      await client.read();
      await client.read();

      expect(body, contains('film.mkv'));
    });
  });

  group('transferring', () {
    setUp(() async {
      await boot();
      await client.signIn();
    });

    test('takes a file and writes it where it belongs', () async {
      final data = await client.passive();
      client.command('STOR hello.txt');
      await client.read(); // 150

      data.add(utf8.encode('привіт'));
      await data.flush();
      await data.close();

      expect(await client.read(), startsWith('226'));
      expect(File('${root.path}/hello.txt').readAsStringSync(), 'привіт');
    });

    test('hands one back byte for byte', () async {
      final bytes = List<int>.generate(5000, (i) => i % 256);
      File('${root.path}/blob.bin').writeAsBytesSync(bytes);

      final data = await client.passive();
      client.command('RETR blob.bin');
      await client.read(); // 150
      final received = await data.fold<List<int>>([], (a, b) => a..addAll(b));
      await client.read(); // 226

      expect(received, bytes);
    });

    test('says how big a file is', () async {
      File('${root.path}/blob.bin').writeAsBytesSync(List.filled(1234, 7));

      expect(await client.send('SIZE blob.bin'), '213 1234');
    });

    test('a file that is not there is refused, not invented', () async {
      expect(await client.send('SIZE nope.bin'), startsWith('550'));
      expect(await client.send('RETR nope.bin'), startsWith('550'));
    });
  });

  group('changing things', () {
    setUp(() async {
      await boot();
      await client.signIn();
    });

    test('makes and removes a directory', () async {
      expect(await client.send('MKD Нове'), startsWith('257'));
      expect(Directory('${root.path}/Нове').existsSync(), isTrue);

      expect(await client.send('RMD Нове'), startsWith('250'));
      expect(Directory('${root.path}/Нове').existsSync(), isFalse);
    });

    test('refuses to remove a directory with anything in it', () async {
      Directory('${root.path}/Full').createSync();
      File('${root.path}/Full/a.txt').writeAsStringSync('a');

      expect(
        await client.send('RMD Full'),
        startsWith('550'),
        reason: 'one wrong path must not empty a drive',
      );
    });

    test('deletes a file', () async {
      File('${root.path}/gone.txt').writeAsStringSync('x');

      expect(await client.send('DELE gone.txt'), startsWith('250'));
      expect(File('${root.path}/gone.txt').existsSync(), isFalse);
    });

    test('renames in two steps', () async {
      File('${root.path}/old.txt').writeAsStringSync('x');

      expect(await client.send('RNFR old.txt'), startsWith('350'));
      expect(await client.send('RNTO new.txt'), startsWith('250'));
      expect(File('${root.path}/new.txt').readAsStringSync(), 'x');
    });
  });

  group('read only', () {
    setUp(() async {
      await boot(readOnly: true);
      await client.signIn();
      File('${root.path}/film.mkv').writeAsStringSync('x');
    });

    test('refuses everything that writes', () async {
      expect(await client.send('STOR new.txt'), startsWith('550'));
      expect(await client.send('DELE film.mkv'), startsWith('550'));
      expect(await client.send('MKD dir'), startsWith('550'));
      expect(File('${root.path}/film.mkv').existsSync(), isTrue);
    });

    test('but still hands files out', () async {
      expect(await client.send('SIZE film.mkv'), startsWith('213'));
    });
  });

  group('the server itself', () {
    test('says when it is running and on which port', () async {
      await boot();

      expect(server.isRunning, isTrue);
      expect(server.boundPort, greaterThan(0));
    });

    test('makes the shared directory when it is missing', () async {
      final missing = Directory(
        '${Directory.systemTemp.path}/ftp-absent-${DateTime.now().microsecondsSinceEpoch}',
      );
      final made = FtpServer(
        root: missing,
        credentials: const FtpCredentials(username: 'a', password: 'b'),
        port: 0,
      );

      await made.start();
      expect(missing.existsSync(), isTrue);

      await made.stop();
      missing.deleteSync(recursive: true);
    });

    test('stopping refuses new connections', () async {
      await boot();
      final port = server.boundPort;
      await server.stop();

      expect(
        () => Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
        ).timeout(const Duration(seconds: 2)),
        throwsA(anything),
      );
      // The teardown's stop is harmless twice over.
      await server.start();
    });
  });
}
