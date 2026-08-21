import 'dart:async';
import 'dart:io';

import 'package:ashdi_finder/ashdi_finder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/core/error_message.dart';

void main() {
  group('why a voice-over would not open', () {
    AshdiException because(Object cause) =>
        AshdiException('не вдалося', cause: cause);

    test('a refused certificate names the certificate, and the clock', () {
      final message = describeAshdiFailure(
        because(const HandshakeException('CERTIFICATE_VERIFY_FAILED')),
      );

      expect(message, contains('сертифікат'));
      expect(
        message,
        contains('дату'),
        reason: 'a wrong clock looks the same and is the quicker fix',
      );
    });

    test('a name that does not resolve says so, not "no connection"', () {
      final message = describeAshdiFailure(
        because(const SocketException('Failed host lookup: ashdi.vip')),
      );

      expect(message, contains('DNS'));
      expect(message, isNot(contains('сертифікат')));
    });

    test('a refused connection is neither of those', () {
      final message = describeAshdiFailure(
        because(
          const SocketException(
            'Connection refused',
            osError: OSError('Connection refused', 111),
          ),
        ),
      );

      expect(message, contains('мережа'));
      expect(message, contains('Connection refused'));
    });

    test('a timeout is a timeout', () {
      expect(
        describeAshdiFailure(because(TimeoutException('slow'))),
        contains('вчасно'),
      );
    });

    test('anything else still carries what it was', () {
      final message = describeAshdiFailure(because(StateError('odd')));

      expect(
        message,
        contains('odd'),
        reason: 'a cause nobody anticipated must not be swallowed',
      );
    });

    test('a failure with no cause is its own message', () {
      expect(
        describeAshdiFailure(const AshdiException('сторінка без потоку')),
        'сторінка без потоку',
      );
    });
  });
}
