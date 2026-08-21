import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/data/tls_probe.dart';

void main() {
  group('does the certificate name the host', () {
    TlsReport report(String subject) =>
        TlsReport(host: 'ashdi.vip', subject: subject, issuer: 'CN=Someone');

    test('an exact name matches', () {
      expect(report('CN=ashdi.vip, O=Whoever').matchesHost, isTrue);
    });

    test('a wildcard covers a subdomain, not the bare name', () {
      const wildcard = TlsReport(
        host: 'a.ashdi.vip',
        subject: 'CN=*.ashdi.vip',
      );

      expect(wildcard.matchesHost, isTrue);
    });

    test("a provider's block page does not match, and that is the point", () {
      expect(
        report('CN=block.provider.ua, O=Provider').matchesHost,
        isFalse,
        reason: 'this is what tells interception apart from a bad root',
      );
    });

    test('a lookalike suffix does not count as a match', () {
      expect(
        report('CN=notashdi.vip').matchesHost,
        isFalse,
        reason: 'ashdi.vip must not match notashdi.vip',
      );
    });

    test('no certificate at all is not a match', () {
      expect(const TlsReport(host: 'ashdi.vip').matchesHost, isFalse);
    });

    test('a subject without a common name is not a match', () {
      expect(report('O=Whoever, C=UA').matchesHost, isFalse);
    });
  });

  group('what it says', () {
    test('names the address the box resolved, not the one we expect', () {
      const found = TlsReport(
        host: 'ashdi.vip',
        addresses: ['10.0.0.1'],
        subject: 'CN=block.provider.ua',
        issuer: 'CN=Provider CA',
      );

      expect(found.summary, contains('10.0.0.1'));
      expect(found.summary, contains('block.provider.ua'));
      expect(found.summary, contains('Provider CA'));
    });

    test('says so when nothing resolved', () {
      const nothing = TlsReport(host: 'ashdi.vip');

      expect(nothing.summary, contains('не визначилась'));
    });
  });
}
