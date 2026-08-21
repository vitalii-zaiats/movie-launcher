/// Base class for every error surfaced by this package.
///
/// It is `sealed`, so a `switch` over a caught [KinostrainException] is
/// exhaustively checked by the analyzer.
sealed class KinostrainException implements Exception {
  const KinostrainException(this.message);

  /// Human readable description, safe to log.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The server answered, but with a non-2xx status code.
final class KinostrainHttpException extends KinostrainException {
  KinostrainHttpException({
    required this.statusCode,
    required this.uri,
    this.body,
  }) : super('HTTP $statusCode for $uri');

  final int statusCode;
  final Uri uri;

  /// Raw response body, truncated to a sane length for logging.
  final String? body;

  /// The resource does not exist (unknown slug, unknown id).
  bool get isNotFound => statusCode == 404;

  /// The API refused the request rate.
  bool get isRateLimited => statusCode == 429;

  /// The failure is on the server side and a retry may succeed.
  bool get isServerError => statusCode >= 500;
}

/// The request never produced a response: no connectivity, DNS failure,
/// TLS failure or a timeout.
final class KinostrainNetworkException extends KinostrainException {
  KinostrainNetworkException(this.uri, this.cause)
    : super('Network failure for $uri: $cause');

  final Uri uri;

  /// The original error (`SocketException`, `ClientException`, `TimeoutException`, ...).
  final Object cause;
}

/// The response arrived but could not be decoded into the expected shape.
///
/// Thrown when the upstream API changes: a required field disappears or
/// changes type. The [message] names the offending field.
final class KinostrainSerializationException extends KinostrainException {
  KinostrainSerializationException(super.message, {this.cause});

  final Object? cause;
}
