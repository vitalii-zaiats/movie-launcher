import 'dart:convert';
import 'dart:typed_data';

/// A single HTTP request the client wants performed.
///
/// Deliberately minimal: the API only ever needs `GET` and a JSON `POST`, so
/// an adapter for any HTTP library is a few lines long.
final class KinostrainRequest {
  const KinostrainRequest({
    required this.method,
    required this.url,
    this.headers = const {},
    this.body,
  });

  /// `GET` or `POST`, upper-case.
  final String method;

  final Uri url;

  final Map<String, String> headers;

  /// Already-encoded request body, or `null` for a body-less request.
  /// When non-null, `headers` contains `Content-Type: application/json`.
  final String? body;

  @override
  String toString() => '$method $url';
}

/// The result of a [KinostrainRequest].
///
/// Construct it with [KinostrainResponse.bytes] when the adapter can hand over
/// the raw payload, and with [KinostrainResponse.text] when it only exposes a
/// decoded string.
final class KinostrainResponse {
  /// Wraps a raw payload. Preferred: the client decodes it as UTF-8 itself,
  /// which is what the API actually sends even though it advertises no charset.
  const KinostrainResponse.bytes({
    required this.statusCode,
    required Uint8List bodyBytes,
    this.headers = const {},
  }) : _bodyBytes = bodyBytes;

  /// Wraps an already-decoded body. Only use this when the adapter guarantees
  /// the string was decoded as UTF-8 — decoding `application/json` without a
  /// charset as latin-1 mangles Cyrillic titles.
  KinostrainResponse.text({
    required this.statusCode,
    required String body,
    this.headers = const {},
  }) : _bodyBytes = Uint8List.fromList(utf8.encode(body));

  final int statusCode;
  final Map<String, String> headers;

  final Uint8List _bodyBytes;

  Uint8List get bodyBytes => _bodyBytes;

  /// The payload decoded as UTF-8, never throwing on malformed input.
  String get body => utf8.decode(_bodyBytes, allowMalformed: true);

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  @override
  String toString() =>
      'KinostrainResponse($statusCode, ${_bodyBytes.length} bytes)';
}

/// What the client talks to instead of a concrete HTTP library.
///
/// The core package ships no implementation, so it stays free of any HTTP
/// dependency. Use `package:kinostrain_api_http` for a `package:http` adapter,
/// or write your own — for `dio` it is roughly:
///
/// ```dart
/// class DioTransport implements KinostrainTransport {
///   DioTransport(this._dio);
///   final Dio _dio;
///
///   @override
///   Future<KinostrainResponse> send(KinostrainRequest request) async {
///     final response = await _dio.requestUri<List<int>>(
///       request.url,
///       data: request.body,
///       options: Options(
///         method: request.method,
///         headers: request.headers,
///         responseType: ResponseType.bytes,
///         validateStatus: (_) => true,
///       ),
///     );
///     return KinostrainResponse.bytes(
///       statusCode: response.statusCode ?? 0,
///       bodyBytes: Uint8List.fromList(response.data ?? const []),
///     );
///   }
///
///   @override
///   void close() => _dio.close();
/// }
/// ```
///
/// Implementations must not throw on a non-2xx status — return the response
/// and let the client raise `KinostrainHttpException`. Any other failure
/// (socket, DNS, TLS) should be thrown; the client wraps it in
/// `KinostrainNetworkException`.
abstract interface class KinostrainTransport {
  /// Performs [request] and completes with the raw response.
  Future<KinostrainResponse> send(KinostrainRequest request);

  /// Releases resources held by the underlying library, if any.
  void close();
}
