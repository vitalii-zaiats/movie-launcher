import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/theme/nocturne.dart';
import 'package:launcher/widgets/focusable.dart';

void main() {
  Future<void> pump(WidgetTester tester, {bool? pointer}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: pointer == null
            ? null
            : Nocturne.themeFor(
                accent: Nocturne.accents.first.color,
                ground: Nocturne.grounds.first.color,
                pointer: pointer,
              ),
        home: Scaffold(
          body: Focusable(
            onSelect: () {},
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    // The focus glow pulses while focused, so this pumps a span rather than
    // settling.
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// Only what the tile itself installs — Scaffold and friends bring their own
  /// mouse regions, and counting those would prove nothing.
  Finder inTile(Type type) =>
      find.descendant(of: find.byType(Focusable), matching: find.byType(type));

  testWidgets('a tile carries no pointer handlers by default', (tester) async {
    await pump(tester, pointer: false);

    expect(
      inTile(MouseRegion),
      findsNothing,
      reason: 'a remote without a gyroscope never produces a pointer',
    );
    expect(inTile(GestureDetector), findsNothing);
  });

  testWidgets('and none at all with no theme extension in scope', (
    tester,
  ) async {
    await pump(tester);

    expect(inTile(MouseRegion), findsNothing);
  });

  testWidgets('switching it on brings them back', (tester) async {
    await pump(tester, pointer: true);

    expect(inTile(MouseRegion), findsOneWidget);
    expect(inTile(GestureDetector), findsOneWidget);
    expect(
      tester.widget<MouseRegion>(inTile(MouseRegion)).cursor,
      SystemMouseCursors.click,
    );
  });

  testWidgets('the tile itself is there either way', (tester) async {
    await pump(tester, pointer: false);
    expect(inTile(SizedBox), findsWidgets);

    await pump(tester, pointer: true);
    expect(inTile(SizedBox), findsWidgets);
  });
}
