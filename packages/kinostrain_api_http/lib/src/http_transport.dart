import 'package:http/http.dart' as http;
import 'package:kinostrain_api/kinostrain_api.dart';

/// A [KinostrainTransport] backed by `package:http`.
///
/// ```dart
/// final api = KinostrainApi(transport: HttpTransport());
/// ```
///
/// Pass [client] to reuse an existing connection pool or to wrap requests with
/// retry, caching or logging — for example `RetryClient` from
/// `package:http/retry.dart`. The caller then owns it: [close] leaves a
/// supplied client open, and only shuts down one this transport created.
class HttpTransport implements KinostrainTransport {
  HttpTransport({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  @override
  Future<KinostrainResponse> send(KinostrainRequest request) async {
    final httpRequest = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    if (request.body != null) {
      // `Request.body` encodes as UTF-8 unless the content-type says otherwise.
      httpRequest.body = request.body!;
    }

    final streamed = await _client.send(httpRequest);
    final response = await http.Response.fromStream(streamed);

    // Hand over raw bytes: the API omits the charset on `application/json`,
    // which would make `response.body` decode as latin-1.
    return KinostrainResponse.bytes(
      statusCode: response.statusCode,
      bodyBytes: response.bodyBytes,
      headers: response.headers,
    );
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
