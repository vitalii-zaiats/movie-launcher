import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/widgets/dpad_keyboard.dart';
import 'package:launcher/theme/nocturne.dart';
import 'package:launcher/widgets/focusable.dart';
import 'package:launcher/widgets/status_views.dart';

/// These cover the parts a remote actually touches. Anything that paints a
/// poster goes through `CachedNetworkImage`, whose cache manager wants a
/// writable temp directory the widget tester does not provide — the data
/// behind those screens is covered by the cubit tests instead.
void main() {
  Widget host(Widget child) => MaterialApp(
    theme: Nocturne.themeFor(accent: Nocturne.accent, ground: Nocturne.bg),
    home: Scaffold(body: Center(child: child)),
  );

  group('Focusable', () {
    testWidgets('OK on the remote selects it', (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        host(
          Focusable(
            autofocus: true,
            onSelect: () => selected++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();

      expect(selected, 1);
    });

    testWidgets('Enter and the gamepad button do the same', (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        host(
          Focusable(
            autofocus: true,
            onSelect: () => selected++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
      await tester.pump();

      expect(selected, 2);
    });

    testWidgets('a direction key is left for the traversal to handle', (
      tester,
    ) async {
      var selected = 0;
      await tester.pumpWidget(
        host(
          Focusable(
            autofocus: true,
            onSelect: () => selected++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(selected, 0);
    });

    testWidgets('reports gaining and losing focus', (tester) async {
      final states = <bool>[];
      final second = FocusNode();
      addTearDown(second.dispose);

      await tester.pumpWidget(
        host(
          Row(
            children: [
              Focusable(
                autofocus: true,
                onSelect: () {},
                onFocusChange: states.add,
                child: const SizedBox(width: 50, height: 50),
              ),
              Focus(
                focusNode: second,
                child: const SizedBox(width: 50, height: 50),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(states, [true]);

      second.requestFocus();
      await tester.pump();

      expect(states, [true, false]);
    });

    testWidgets('draws the accent ring only while focused', (tester) async {
      final other = FocusNode();
      addTearDown(other.dispose);

      await tester.pumpWidget(
        host(
          Row(
            children: [
              Focusable(
                autofocus: true,
                onSelect: () {},
                child: const SizedBox(width: 50, height: 50),
              ),
              Focus(
                focusNode: other,
                child: const SizedBox(width: 50, height: 50),
              ),
            ],
          ),
        ),
      );
      // Not pumpAndSettle: the focus glow breathes on a repeating controller
      // and never settles, which is the whole point of it.
      await tester.pump(const Duration(milliseconds: 200));

      BoxDecoration decorationNow() {
        final container = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(Focusable),
            matching: find.byType(AnimatedContainer),
          ),
        );
        return container.decoration! as BoxDecoration;
      }

      final focused = decorationNow();
      expect((focused.border! as Border).top.color, isNot(Colors.transparent));
      expect(focused.boxShadow, isNotEmpty, reason: 'the glow is on');

      other.requestFocus();
      await tester.pump(const Duration(milliseconds: 400));

      final blurred = decorationNow();
      expect((blurred.border! as Border).top.color, Colors.transparent);
      expect(blurred.boxShadow, isEmpty);
    });

    testWidgets('the glow keeps breathing while focused', (tester) async {
      await tester.pumpWidget(
        host(
          Focusable(
            autofocus: true,
            onSelect: () {},
            child: const SizedBox(width: 50, height: 50),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      double blurNow() {
        final container = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(Focusable),
            matching: find.byType(AnimatedContainer),
          ),
        );
        return ((container.decoration! as BoxDecoration).boxShadow!)
            .single
            .blurRadius;
      }

      final first = blurNow();
      await tester.pump(const Duration(milliseconds: 500));

      expect(blurNow(), isNot(closeTo(first, 0.01)));
    });
  });

  group('DpadKeyboard', () {
    testWidgets('reports the character that was pressed', (tester) async {
      final typed = <String>[];
      await tester.pumpWidget(
        host(
          SingleChildScrollView(
            child: DpadKeyboard(
              onKey: typed.add,
              onBackspace: () {},
              onClear: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      // 'А' autofocuses, so OK types it without any navigation.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();

      expect(typed, ['А']);
    });

    testWidgets('offers Ukrainian, Latin and the editing keys', (tester) async {
      await tester.pumpWidget(
        host(
          SingleChildScrollView(
            child: DpadKeyboard(
              onKey: (_) {},
              onBackspace: () {},
              onClear: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Ї'), findsOneWidget);
      expect(find.text('Q'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('Пробіл'), findsOneWidget);
      expect(find.text('⌫'), findsOneWidget);
      expect(find.text('Очистити'), findsOneWidget);
    });
  });

  group('status views', () {
    testWidgets('an error offers a retry the remote can reach', (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        host(ErrorView(message: 'Немає зʼєднання', onRetry: () => retried++)),
      );
      await tester.pump();

      expect(find.text('Немає зʼєднання'), findsOneWidget);

      // The retry button autofocuses, so OK is all it takes.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();

      expect(retried, 1);
    });

    testWidgets('an error with nothing to retry shows no button', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const ErrorView(message: 'Пошук не вдався')),
      );
      await tester.pump();

      expect(find.text('Спробувати ще раз'), findsNothing);
    });
  });
}
