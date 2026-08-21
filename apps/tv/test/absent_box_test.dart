import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/platform/absent_box.dart';

void main() {
  const box = AbsentBox();

  test('a machine with no launcher half answers, it does not throw', () async {
    // The screens treat absence as absence — an empty list hides its own row,
    // and a section with nothing in it hides its own tab. Throwing would turn
    // every one of those into an error somebody has to read.
    expect(await box.apps(), isEmpty);
    expect(await box.storage(), isEmpty);
    expect(await box.roots(), isEmpty);
    expect(await box.listDir('/'), isEmpty);
    expect(await box.abis(), isEmpty);
    expect(await box.art('x'), isNull);
    expect(await box.display(), isNull);
  });

  test('and refuses what it cannot do rather than pretending', () async {
    expect(await box.launch('x'), isFalse);
    expect(await box.install('x'), isFalse);
    expect(await box.canInstall(), isFalse);
    expect(await box.canReadFiles(), isFalse);
    expect(await box.openWeb('https://x.test'), isFalse);
    expect(await box.preferMode(1), isFalse);
    expect(await box.holdMulticast(), isFalse);
  });

  test('its event stream never ends', () async {
    // A stream that closed would read as the machine going away, and the shell
    // listens to this for the lifetime of the app.
    await expectLater(box.events().isEmpty, completion(isTrue));
  });

  test('staging has nowhere to stage', () async {
    expect(await box.stagingDir(), isEmpty);
    await expectLater(box.clearStaging(), completes);
  });
}
