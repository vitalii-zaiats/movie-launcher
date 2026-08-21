import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/widgets/focusable.dart';
import 'package:launcher/widgets/hardware_typing.dart';

void main() {
  late List<String> typed;
  late int backspaces;
  late int clears;
  late int selects;

  setUp(() {
    typed = [];
    backspaces = 0;
    clears = 0;
    selects = 0;
  });

  /// A screen the way the real ones are built: the watcher over the top, and
  /// something focusable underneath that the remote still has to reach.
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HardwareTyping(
            onCharacter: typed.add,
            onBackspace: () => backspaces++,
            onClear: () => clears++,
            child: Focusable(
              autofocus: true,
              onSelect: () => selects++,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      ),
    );
    // The focus glow pulses while focused, so this pumps a span rather than
    // settling.
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('a letter reaches the query', (tester) async {
    await pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);

    expect(typed, ['V', 'L', 'C']);
  });

  testWidgets('and arrives upper-cased, like the on-screen grid', (
    tester,
  ) async {
    await pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);

    expect(typed.single, 'A');
  });

  testWidgets('digits and punctuation count as typing', (tester) async {
    await pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.sendKeyEvent(LogicalKeyboardKey.period);

    expect(typed, ['4', '.']);
  });

  testWidgets('backspace deletes', (tester) async {
    await pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);

    expect(backspaces, 1);
    expect(typed, isEmpty);
  });

  testWidgets('escape clears', (tester) async {
    await pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);

    expect(clears, 1);
  });

  group('what it must not swallow', () {
    testWidgets('the arrows, which are how the remote moves', (tester) async {
      await pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

      expect(typed, isEmpty);
    });

    testWidgets('OK, which still presses what has focus', (tester) async {
      await pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(typed, isEmpty);
      expect(
        selects,
        1,
        reason: 'Enter is OK on a remote, and the tile under it acted',
      );
    });

    testWidgets('space, which is also OK on a keyboard', (tester) async {
      await pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);

      expect(typed, isEmpty);
    });

    testWidgets('a shortcut — Ctrl+V is not a letter', (tester) async {
      await pump(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

      expect(typed, isEmpty);
    });
  });

  testWidgets('it never takes focus away from the interface', (tester) async {
    await pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);

    expect(
      selects,
      0,
      reason: 'typing must not press whatever happens to be focused',
    );
    expect(typed, ['A']);
  });
}
