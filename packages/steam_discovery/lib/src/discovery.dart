import 'dart:typed_data';

import 'protobuf.dart';

/// A Steam client answering on the local network.
///
/// Field numbers below come from `CMsgRemoteClientBroadcastStatus` in
/// [ihslib](https://github.com/mariotaku/ihslib) — a working implementation of
/// the same protocol — rather than from a capture, because a host only
/// broadcasts while Steam is running.
class SteamHost {
  const SteamHost({
    required this.address,
    required this.hostname,
    required this.clientId,
    this.connectPort,
    this.enabledServices = 0,
    this.gamesRunning = false,
    this.screenLocked = false,
    this.remotePlayActive = false,
    this.macAddresses = const [],
  });

  /// Where the datagram came from. Not in the message — Steam reports its own
  /// addresses in a field, but the one that answered is the one to trust.
  final String address;

  /// What the machine calls itself, which is what a person will recognise.
  final String hostname;

  /// Identifies the Steam client, and stays the same across restarts. What a
  /// host list should be keyed by.
  final int clientId;

  final int? connectPort;

  /// Bitmask; [streamsGames] is the bit worth asking about.
  final int enabledServices;

  final bool gamesRunning;

  /// The machine is at a lock screen. Streaming from one refuses until
  /// somebody logs in, which is worth saying before the attempt rather than
  /// after.
  final bool screenLocked;

  final bool remotePlayActive;

  final List<String> macAddresses;

  /// `k_ERemoteClientServiceGameStreaming`.
  static const gameStreaming = 2;

  /// Whether this host offers game streaming at all — the whole point of
  /// finding it. A host with the service off is a machine Steam Link will see
  /// and refuse.
  bool get streamsGames => enabledServices & gameStreaming != 0;

  @override
  bool operator ==(Object other) =>
      other is SteamHost && other.clientId == clientId;

  @override
  int get hashCode => clientId.hashCode;

  @override
  String toString() => 'SteamHost($hostname at $address)';
}

/// Steam's in-home streaming discovery, as bytes.
///
/// Builds the datagram to broadcast and reads the ones that come back. Sending
/// them is the caller's job — this package opens no socket, so the same code
/// is testable without a network and portable to whatever the platform gives.
///
/// The protocol is not published by Valve. Everything here follows
/// [ihslib](https://github.com/mariotaku/ihslib): the framing is
/// `magic + uint32 header length + header + uint32 body length + body`, both
/// halves protobuf, and the messages are `CMsgRemoteClientBroadcastHeader`
/// and friends.
class SteamDiscovery {
  const SteamDiscovery({required this.clientId});

  /// This box's own id, invented once and kept. Steam echoes it back and uses
  /// it to tell devices apart, so a new one per scan would look like a new
  /// device per scan.
  final int clientId;

  /// The port hosts listen and answer on. Both ends of the conversation.
  static const port = 27036;

  /// `ff ff ff ff 21 4c 5f a0`. Anything not starting with this is somebody
  /// else's traffic on the same port.
  static final magic = Uint8List.fromList([
    0xff,
    0xff,
    0xff,
    0xff,
    0x21,
    0x4c,
    0x5f,
    0xa0,
  ]);

  static const _msgDiscovery = 0;
  static const _msgStatus = 1;

  /// The datagram to broadcast to 255.255.255.255:[port].
  Uint8List discoveryRequest({int sequence = 1}) {
    final body = ProtoWriter()..varintField(1, sequence);
    return _frame(_msgDiscovery, body.take());
  }

  /// Reads a datagram into a host, or `null` when it is not one.
  ///
  /// Null for anything that is not a well-formed status broadcast: the wrong
  /// magic, a truncated length, our own request coming back off the broadcast,
  /// or a message with no hostname in it. Any machine on the network can send
  /// to this port, so nothing here may assume it is being spoken to honestly.
  SteamHost? readStatus(Uint8List datagram, {required String from}) {
    final parts = _unframe(datagram);
    if (parts == null) return null;

    final (header, body) = parts;

    var messageType = _msgDiscovery;
    var sender = 0;
    for (final field in readMessage(header)) {
      switch (field.number) {
        case 1 when field.wireType == ProtoField.varint:
          sender = field.asInt;
        case 2 when field.wireType == ProtoField.varint:
          messageType = field.asInt;
      }
    }

    if (messageType != _msgStatus) return null;

    String? hostname;
    int? connectPort;
    var services = 0;
    var gamesRunning = false;
    var screenLocked = false;
    var remotePlay = false;
    final macs = <String>[];

    for (final field in readMessage(body)) {
      switch (field.number) {
        case 3 when field.wireType == ProtoField.varint:
          connectPort = field.asInt;
        case 4 when field.wireType == ProtoField.delimited:
          hostname = field.asString;
        case 6 when field.wireType == ProtoField.varint:
          services = field.asInt;
        case 13 when field.wireType == ProtoField.varint:
          screenLocked = field.asBool;
        case 14 when field.wireType == ProtoField.varint:
          gamesRunning = field.asBool;
        case 15 when field.wireType == ProtoField.delimited:
          macs.add(field.asString);
        case 22 when field.wireType == ProtoField.varint:
          remotePlay = field.asBool;
      }
    }

    // A status without a name is not something to put in a list.
    if (hostname == null || hostname.isEmpty) return null;

    return SteamHost(
      address: from,
      hostname: hostname,
      clientId: sender,
      connectPort: connectPort,
      enabledServices: services,
      gamesRunning: gamesRunning,
      screenLocked: screenLocked,
      remotePlayActive: remotePlay,
      macAddresses: macs,
    );
  }

  Uint8List _frame(int messageType, Uint8List body) {
    final header = ProtoWriter()
      // uint64 in the schema, so a varint — not a fixed64, which is the easy
      // mistake and produces a packet Steam ignores in silence.
      ..varintField(1, clientId)
      ..varintField(2, messageType);
    final headerBytes = header.take();

    final out = BytesBuilder()
      ..add(magic)
      ..add(_uint32(headerBytes.length))
      ..add(headerBytes)
      ..add(_uint32(body.length))
      ..add(body);
    return out.takeBytes();
  }

  /// Splits a datagram into its header and body, or `null` if it is malformed.
  (Uint8List, Uint8List)? _unframe(Uint8List datagram) {
    // magic + two length prefixes is the shortest a well-formed packet can be.
    if (datagram.length < magic.length + 8) return null;
    for (var i = 0; i < magic.length; i++) {
      if (datagram[i] != magic[i]) return null;
    }

    final view = datagram.buffer.asByteData(datagram.offsetInBytes);
    var at = magic.length;

    final headerLength = view.getUint32(at, Endian.little);
    at += 4;
    // Guards a length that would run off the end, or leave no room for the
    // body's own prefix. A remote host chose these numbers.
    if (headerLength > datagram.length - at - 4) return null;

    final header = Uint8List.sublistView(datagram, at, at + headerLength);
    at += headerLength;

    final bodyLength = view.getUint32(at, Endian.little);
    at += 4;
    if (bodyLength > datagram.length - at) return null;

    return (header, Uint8List.sublistView(datagram, at, at + bodyLength));
  }

  static Uint8List _uint32(int value) {
    final bytes = Uint8List(4);
    ByteData.view(bytes.buffer).setUint32(0, value, Endian.little);
    return bytes;
  }
}
