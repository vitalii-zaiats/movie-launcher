import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/core/nav_tab.dart';
import 'package:launcher/features/home/widgets/top_bar.dart';
import 'package:launcher/widgets/focusable.dart';

void main() {
  /// The home screen in miniature: a bar that does not scroll, over rails that
  /// do. Nothing here paints a poster, which is what keeps it testable.
  Widget harness({
    required ScrollController controller,
    required VoidCallback onEnter,
  }) => MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          TopBar(
            destinations: const [NavTab.search, NavTab.home, NavTab.catalog],
            selected: NavTab.home,
            link: 'wifi',
            onSelect: (_) {},
            onEnter: onEnter,
          ),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: 12,
              itemBuilder: (context, index) => Focusable(
                autofocus: index == 6,
                onSelect: () {},
                child: const SizedBox(height: 180),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  testWidgets('walking up into the bar is reported', (tester) async {
    var entered = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      harness(controller: controller, onEnter: () => entered++),
    );
    // The focus glow pulses for as long as something is focused, so this pumps
    // a fixed span rather than settling.
    await tester.pump(const Duration(milliseconds: 100));

    // Up out of the rails, however many rows it takes to leave them.
    for (var i = 0; i < 12 && entered == 0; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(entered, greaterThan(0));
  });

  testWidgets('and puts the rails back at the top', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    void toTop() {
      if (!controller.hasClients || controller.offset <= 0) return;
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }

    await tester.pumpWidget(harness(controller: controller, onEnter: toTop));
    await tester.pump(const Duration(milliseconds: 100));

    controller.jumpTo(600);
    await tester.pump();
    expect(controller.offset, 600);

    for (var i = 0; i < 12 && controller.offset > 0; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(
      controller.offset,
      0,
      reason: 'a highlighted tab over a half-scrolled hero has no way back',
    );
  });
}
