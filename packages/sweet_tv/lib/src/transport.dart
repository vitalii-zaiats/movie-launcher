import 'dart:convert';
import 'dart:typed_data';

/// One request the client wants performed.
///
/// A function typedef rather than an interface would not do here: unlike the
/// playlist and catalogue packages, this API needs a JSON `POST` as well as a
/// `GET`, and headers that differ per host.
final class SweetTvRequest {
  const SweetTvRequest({
    required this.method,
    required this.url,
    this.headers = const {},
    this.body,
  });

  /// `GET` or `POST`, upper-case.
  final String method;

  final Uri url;

  final Map<String, String> headers;

  /// Already-encoded JSON, or `null` for a body-less request.
  final String? body;

  @override
  String toString() => '$method $url';
}

/// What came back.
final class SweetTvResponse {
  /// Preferred: the client decodes the payload as UTF-8 itself.
  const SweetTvResponse.bytes({
    required this.statusCode,
    required Uint8List bodyBytes,
  }) : _bytes = bodyBytes;

  /// For an adapter that only exposes a decoded string. Use it only when that
  /// string was decoded as UTF-8 — this API answers `application/json` with no
  /// charset, and latin-1 turns every Ukrainian title into mojibake.
  SweetTvResponse.text({required this.statusCode, required String body})
    : _bytes = const Utf8Encoder().convert(body);

  final int statusCode;
  final Uint8List _bytes;

  String get body => utf8.decode(_bytes, allowMalformed: true);

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// What the client talks to instead of an HTTP library.
///
/// Must not throw on a non-2xx status — return the response and let the client
/// raise. Anything else (socket, DNS, TLS) should be thrown; the client wraps
/// it.
typedef SweetTvTransport = Future<SweetTvResponse> Function(SweetTvRequest);
