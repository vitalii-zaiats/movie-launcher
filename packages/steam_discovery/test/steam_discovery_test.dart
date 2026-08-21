import 'dart:typed_data';

import 'package:steam_discovery/steam_discovery.dart';
import 'package:test/test.dart';

const _discovery = SteamDiscovery(clientId: 0x1234);

/// Builds a datagram the way the protocol describes it, by hand.
///
/// Deliberately not built with the package's own writer: a test that encodes
/// with the code under test and then decodes with it proves only that the two
/// agree with each other.
Uint8List datagram({
  required List<int> header,
  required List<int> body,
  List<int>? magic,
  int? headerLength,
  int? bodyLength,
}) {
  Uint8List u32(int value) {
    final bytes = Uint8List(4);
    ByteData.view(bytes.buffer).setUint32(0, value, Endian.little);
    return bytes;
  }

  return Uint8List.fromList([
    ...(magic ?? SteamDiscovery.magic),
    ...u32(headerLength ?? header.length),
    ...header,
    ...u32(bodyLength ?? body.length),
    ...body,
  ]);
}

/// `client_id` varint (field 1) and `msg_type` varint (field 2).
List<int> header({int clientId = 0x1234, int type = 1}) => [
  0x08,
  ...varint(clientId),
  0x10,
  type,
];

List<int> varint(int value) {
  final out = <int>[];
  var rest = value;
  while (true) {
    final byte = rest & 0x7f;
    rest = rest >>> 7;
    if (rest == 0) {
      out.add(byte);
      return out;
    }
    out.add(byte | 0x80);
  }
}

/// A length-delimited field. The tag is itself a varint, so anything past
/// field 15 takes two bytes — the trap that makes hand-written protobuf wrong.
List<int> string(int field, String value) => [
  ...varint((field << 3) | 2),
  ...varint(value.codeUnits.length),
  ...value.codeUnits,
];

/// A varint field, tag and value both encoded properly.
List<int> number(int field, int value) => [
  ...varint(field << 3),
  ...varint(value),
];

void main() {
  group('the datagram it broadcasts', () {
    late Uint8List request;

    setUp(() => request = _discovery.discoveryRequest());

    test('starts with the magic and nothing else', () {
      expect(request.sublist(0, 8), [
        0xff,
        0xff,
        0xff,
        0xff,
        0x21,
        0x4c,
        0x5f,
        0xa0,
      ]);
    });

    test('carries the client id as a varint, not a fixed64', () {
      final headerLength = ByteData.view(
        request.buffer,
      ).getUint32(8, Endian.little);
      final headerBytes = request.sublist(12, 12 + headerLength);

      expect(headerBytes, [
        0x08,
        ...varint(0x1234),
        0x10,
        0x00,
      ], reason: 'the schema says uint64, and a fixed64 is silently ignored');
    });

    test('and a body with the sequence number', () {
      final headerLength = ByteData.view(
        request.buffer,
      ).getUint32(8, Endian.little);
      final at = 12 + headerLength;
      final bodyLength = ByteData.view(
        request.buffer,
      ).getUint32(at, Endian.little);

      expect(bodyLength, 2);
      expect(request.sublist(at + 4), [0x08, 0x01]);
    });

    test('the port is the one hosts listen on', () {
      expect(SteamDiscovery.port, 27036);
    });
  });

  group('reading a status broadcast', () {
    SteamHost? read(List<int> body, {List<int>? head}) => _discovery.readStatus(
      datagram(header: head ?? header(), body: body),
      from: '192.168.1.10',
    );

    test('takes the hostname and where it came from', () {
      final host = read([
        ...number(3, 27036), // connect_port
        ...string(4, 'GAMING-PC'),
      ]);

      expect(host?.hostname, 'GAMING-PC');
      expect(host?.address, '192.168.1.10');
      expect(host?.connectPort, 27036);
      expect(host?.clientId, 0x1234);
    });

    test('says whether the host streams games at all', () {
      expect(read([...string(4, 'PC'), ...number(6, 2)])?.streamsGames, isTrue);
      expect(
        read([...string(4, 'PC'), ...number(6, 1)])?.streamsGames,
        isFalse,
        reason: 'remote control alone is not game streaming',
      );
      expect(read([...string(4, 'PC'), ...number(6, 6)])?.streamsGames, isTrue);
    });

    test('and the states worth warning about before a stream is tried', () {
      final host = read([
        ...string(4, 'PC'),
        ...number(13, 1), // screen_locked
        ...number(14, 1), // games_running
        ...number(22, 1), // remoteplay_active — a two-byte tag
      ]);

      expect(host?.screenLocked, isTrue);
      expect(host?.gamesRunning, isTrue);
      expect(host?.remotePlayActive, isTrue);
    });

    test('collects every mac address it lists', () {
      final host = read([
        ...string(4, 'PC'),
        ...string(15, 'aa:bb:cc:dd:ee:ff'),
        ...string(15, '11:22:33:44:55:66'),
      ]);

      expect(host?.macAddresses, hasLength(2));
    });

    test('fields are matched by number, not by position', () {
      final host = read([
        ...string(21, '203.0.113.4'), // public_ip_address, later in the schema
        ...number(1, 10), // version, earlier
        ...string(4, 'OUT-OF-ORDER'),
      ]);

      expect(host?.hostname, 'OUT-OF-ORDER');
    });

    test('a field Steam adds later is skipped, not fatal', () {
      final host = read([
        ...string(4, 'PC'),
        ...string(99, 'something new'),
        ...number(111, 42),
      ]);

      expect(host?.hostname, 'PC');
    });

    test('a big client id survives the round trip', () {
      final host = read([
        ...string(4, 'PC'),
      ], head: header(clientId: 0x1122334455667788, type: 1));

      expect(host?.clientId, 0x1122334455667788);
    });
  });

  group('what it refuses', () {
    SteamHost? read(Uint8List bytes) =>
        _discovery.readStatus(bytes, from: '10.0.0.1');

    test('its own request, coming back off the broadcast', () {
      expect(
        _discovery.readStatus(_discovery.discoveryRequest(), from: '10.0.0.1'),
        isNull,
        reason: 'a discovery is not a status, and the box would find itself',
      );
    });

    test('somebody else on the same port', () {
      expect(
        read(
          datagram(
            magic: const [1, 2, 3, 4, 5, 6, 7, 8],
            header: header(),
            body: string(4, 'PC'),
          ),
        ),
        isNull,
      );
    });

    test('a datagram too short to hold its own lengths', () {
      expect(read(Uint8List.fromList(SteamDiscovery.magic)), isNull);
      expect(read(Uint8List(4)), isNull);
      expect(read(Uint8List(0)), isNull);
    });

    test('a header length that runs off the end', () {
      expect(
        read(
          datagram(header: header(), body: string(4, 'PC'), headerLength: 9999),
        ),
        isNull,
      );
    });

    test('a body length that runs off the end', () {
      expect(
        read(
          datagram(header: header(), body: string(4, 'PC'), bodyLength: 9999),
        ),
        isNull,
      );
    });

    test('a status with no name in it', () {
      expect(read(datagram(header: header(), body: number(3, 123))), isNull);
      expect(read(datagram(header: header(), body: string(4, ''))), isNull);
    });

    test('a body that stops mid-string', () {
      expect(
        read(
          datagram(
            header: header(),
            // Claims eight bytes of hostname and supplies three.
            body: const [0x22, 0x08, 0x50, 0x43, 0x21],
          ),
        ),
        isNull,
      );
    });

    test('a varint that never ends', () {
      expect(
        read(datagram(header: header(), body: List.filled(12, 0xff))),
        isNull,
      );
    });
  });

  test('two answers from the same client are one host', () {
    const a = SteamHost(address: '10.0.0.1', hostname: 'PC', clientId: 7);
    const b = SteamHost(
      address: '10.0.0.2',
      hostname: 'PC (wifi)',
      clientId: 7,
    );

    expect({a, b}, hasLength(1), reason: 'one machine, two interfaces');
  });
}
