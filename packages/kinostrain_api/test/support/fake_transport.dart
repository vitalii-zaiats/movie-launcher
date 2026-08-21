import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kinostrain_api/kinostrain_api.dart';

/// Reads one of the fixtures captured from real kinostrain.com traffic.
String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// A [KinostrainTransport] that answers from memory and records what it was
/// asked for.
class FakeTransport implements KinostrainTransport {
  FakeTransport(this._handler);

  /// Always answers with [body] (already-decoded UTF-8 text).
  factory FakeTransport.json(String body, {int statusCode = 200}) =>
      FakeTransport(
        (_) async => KinostrainResponse.bytes(
          statusCode: statusCode,
          bodyBytes: Uint8List.fromList(utf8.encode(body)),
        ),
      );

  /// Always answers with the contents of `test/fixtures/[name]`.
  factory FakeTransport.fixture(String name, {int statusCode = 200}) =>
      FakeTransport.json(fixture(name), statusCode: statusCode);

  /// Always fails the way a dead network would.
  factory FakeTransport.failing(Object error) =>
      FakeTransport((_) async => throw error);

  final Future<KinostrainResponse> Function(KinostrainRequest request) _handler;

  /// Every request that reached the transport, in order.
  final List<KinostrainRequest> requests = [];

  bool closed = false;

  KinostrainRequest get lastRequest => requests.last;

  @override
  Future<KinostrainResponse> send(KinostrainRequest request) {
    requests.add(request);
    return _handler(request);
  }

  @override
  void close() => closed = true;
}
