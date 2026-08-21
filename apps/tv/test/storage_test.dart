import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/core/labels.dart';
import 'package:launcher/platform/box.dart';

void main() {
  group('byteSize', () {
    test('climbs the units', () {
      expect(byteSize(512), '512 Б');
      expect(byteSize(2048), '2 КБ');
      expect(byteSize(5 * 1024 * 1024), '5,0 МБ');
      expect(byteSize(32 * 1024 * 1024 * 1024), '32,0 ГБ');
    });

    test('uses binary units, the way a filesystem reports', () {
      // A megabyte here is 1024², not a million.
      expect(byteSize(1000000), isNot('1,0 МБ'));
      expect(byteSize(1024 * 1024), '1,0 МБ');
    });

    test('a comma marks the decimal, not a dot', () {
      // A dot reads as a thousands separator to half a Ukrainian audience.
      expect(byteSize(1536 * 1024 * 1024), contains(','));
      expect(byteSize(1536 * 1024 * 1024), isNot(contains('.')));
    });

    test('drops the fraction where it would be noise', () {
      // Bytes and kilobytes are whole; so is anything past three digits.
      expect(byteSize(900), '900 Б');
      expect(byteSize(900 * 1024), '900 КБ');
      expect(byteSize(200 * 1024 * 1024), '200 МБ');
    });

    test('nothing is nothing, not a negative', () {
      expect(byteSize(0), '0 Б');
      expect(byteSize(-1), '0 Б');
    });
  });

  group('StorageVolume', () {
    StorageVolume volume({required int total, required int free}) =>
        StorageVolume(
          label: 'Внутрішня',
          path: '/storage/emulated/0/Android/data/tv.kinostrain.launcher/files',
          root: '/storage/emulated/0',
          removable: false,
          totalBytes: total,
          freeBytes: free,
        );

    test('used is what is not free', () {
      final v = volume(total: 100, free: 40);

      expect(v.usedBytes, 60);
      expect(v.usedFraction, closeTo(0.6, 0.001));
    });

    test('a volume that reported nothing does not divide by zero', () {
      final v = volume(total: 0, free: 0);

      expect(v.usedFraction, 0);
      expect(v.isNearlyFull, isFalse);
    });

    test('flags a volume with nowhere left to write', () {
      // The bar turns at 92% used.
      expect(volume(total: 100, free: 5).isNearlyFull, isTrue);
      expect(volume(total: 100, free: 8).isNearlyFull, isTrue);
      expect(volume(total: 100, free: 9).isNearlyFull, isFalse);
      expect(volume(total: 100, free: 20).isNearlyFull, isFalse);
    });

    test('the fraction stays inside its bounds', () {
      // A filesystem can report more free than total; the bar must not
      // overflow its track when it does.
      final v = volume(total: 100, free: 200);

      expect(v.usedFraction, 0);
    });
  });
}
