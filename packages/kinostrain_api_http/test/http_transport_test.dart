import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:kinostrain_api_http/kinostrain_api_http.dart';
import 'package:test/test.dart';

void main() {
  group('HttpTransport', () {
    test('forwards method, url and headers', () async {
      late http.BaseRequest seen;
      final transport = HttpTransport(
        client: MockClient((request) async {
          seen = request;
          return http.Response('{}', 200);
        }),
      );

      await transport.send(
        KinostrainRequest(
          method: 'GET',
          url: Uri.parse('https://api.kinostrain.com/api/catalog?type=movie'),
          headers: const {'Accept': 'application/json'},
        ),
      );

      expect(seen.method, 'GET');
      expect(seen.url.queryParameters['type'], 'movie');
      expect(seen.headers['Accept'], 'application/json');
    });

    test('sends the request body on a POST', () async {
      late String body;
      final transport = HttpTransport(
        client: MockClient((request) async {
          body = request.body;
          return http.Response('{"data":[]}', 200);
        }),
      );

      await transport.send(
        KinostrainRequest(
          method: 'POST',
          url: Uri.parse('https://api.kinostrain.com/api/content/cards'),
          headers: const {'Content-Type': 'application/json'},
          body: '{"slugs":["lihtari"]}',
        ),
      );

      expect(jsonDecode(body), {
        'slugs': ['lihtari'],
      });
    });

    test(
      'preserves Cyrillic text that a latin-1 fallback would mangle',
      () async {
        // The API answers `application/json` with no charset, which is exactly
        // the case where http's own `Response.body` would decode as latin-1.
        const title = 'Зловісні мерці у вогні';
        final transport = HttpTransport(
          client: MockClient(
            (_) async => http.Response.bytes(
              utf8.encode('{"name":"$title"}'),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        );

        final response = await transport.send(
          KinostrainRequest(
            method: 'GET',
            url: Uri.parse('https://api.kinostrain.com/api/content/x'),
          ),
        );

        expect(jsonDecode(response.body), {'name': title});
      },
    );

    test('returns non-2xx responses instead of throwing', () async {
      final transport = HttpTransport(
        client: MockClient((_) async => http.Response('not found', 404)),
      );

      final response = await transport.send(
        KinostrainRequest(
          method: 'GET',
          url: Uri.parse('https://api.kinostrain.com/api/content/nope'),
        ),
      );

      expect(response.statusCode, 404);
      expect(response.isSuccess, isFalse);
    });

    test('propagates a client failure so the api can wrap it', () async {
      final api = KinostrainApi(
        transport: HttpTransport(
          client: MockClient((_) async => throw http.ClientException('down')),
        ),
      );

      await expectLater(
        api.catalog(),
        throwsA(isA<KinostrainNetworkException>()),
      );
    });

    test('drives the full client end to end', () async {
      final api = KinostrainApi(
        transport: HttpTransport(
          client: MockClient((request) async {
            expect(request.url.path, '/api/catalog');
            return http.Response.bytes(
              utf8.encode(
                '{"data":[{"name":"Тест","originalName":"Test","slug":"test",'
                '"type":"movie","format":"film","posterUrl":"u","genres":[],'
                '"seasonsCount":1,"imdbMark":7}],'
                '"meta":{"page":1,"perPage":24,"total":1,"totalPages":1}}',
              ),
              200,
            );
          }),
        ),
      );

      final page = await api.catalog(type: ContentType.movie);

      expect(page.items.single.name, 'Тест');
      expect(page.items.single.imdbMark, 7.0);
      expect(page.hasNextPage, isFalse);
    });

    test('leaves a caller-supplied client open on close()', () async {
      var closed = false;
      final client = _TrackingClient(() => closed = true);

      HttpTransport(client: client).close();
      expect(closed, isFalse, reason: 'the caller still owns the client');

      client.close();
      expect(closed, isTrue);
    });
  });
}

class _TrackingClient extends http.BaseClient {
  _TrackingClient(this.onClose);

  final void Function() onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      throw UnimplementedError();

  @override
  void close() => onClose();
}
