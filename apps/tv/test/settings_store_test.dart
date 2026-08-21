import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/data/settings_store.dart';
import 'package:launcher/theme/nocturne.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await SettingsStore.open();
  });

  group('defaults', () {
    test('starts on the palette the design was drawn in', () {
      expect(store.value.accentId, 'blurple');
      expect(store.value.groundId, 'nocturne');
      expect(store.value.idleMinutes, 8);
      expect(store.value.focusGlow, isTrue);
      expect(store.value.idleEnabled, isTrue);
      expect(store.value.uiScale, 1, reason: 'the design as drawn');
    });
  });

  group('changing a setting', () {
    test('notifies listeners so the theme can rebuild', () async {
      var notified = 0;
      store.listenable.addListener(() => notified++);

      await store.setAccent('teal');

      expect(notified, 1);
      expect(store.value.accentId, 'teal');
    });

    test('survives a restart', () async {
      await store.setAccent('amber');
      await store.setGround('ink');
      await store.setIdleMinutes(30);
      await store.setFocusGlow(false);
      await store.setUiScale(1.15);

      final reopened = await SettingsStore.open();

      expect(reopened.value.accentId, 'amber');
      expect(reopened.value.groundId, 'ink');
      expect(reopened.value.idleMinutes, 30);
      expect(reopened.value.focusGlow, isFalse);
      expect(reopened.value.uiScale, 1.15);
    });

    test('every home row is shown until one is switched off', () {
      expect(store.value.hiddenRails, isEmpty);
      expect(store.value.showsRail('anime'), isTrue);
    });

    test('toggling a row hides it, and says so', () async {
      expect(await store.toggleRail('anime'), isFalse);
      expect(store.value.showsRail('anime'), isFalse);

      expect(await store.toggleRail('anime'), isTrue);
      expect(store.value.showsRail('anime'), isTrue);
    });

    test('hidden rows survive a restart', () async {
      await store.toggleRail('anime');
      await store.toggleRail('tv');

      final reopened = await SettingsStore.open();

      expect(reopened.value.showsRail('anime'), isFalse);
      expect(reopened.value.showsRail('tv'), isFalse);
      expect(reopened.value.showsRail('movies'), isTrue);
    });

    test('a row nobody has heard of yet is shown, not hidden', () async {
      await store.toggleRail('anime');

      expect(
        store.value.showsRail('rail-added-in-a-later-version'),
        isTrue,
        reason: 'storing what is hidden is what makes a new row appear',
      );
    });

    test('zero minutes turns the idle screen off', () async {
      await store.setIdleMinutes(0);

      expect(store.value.idleEnabled, isFalse);
    });
  });

  group('handing it around', () {
    testWidgets('a RepositoryProvider accepts it', (tester) async {
      // It refuses a Listenable outright — it cannot rebuild dependents, so
      // being handed one is nearly always a mistake. The store therefore keeps
      // its change signal on `listenable` rather than being one itself, and
      // this is the test that says so.
      SettingsStore? read;

      await tester.pumpWidget(
        RepositoryProvider<SettingsStore>.value(
          value: store,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                read = context.read<SettingsStore>();
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(read, same(store));
      expect(read?.value.accentId, 'blurple');
    });

    testWidgets('a rebuild follows a change', (tester) async {
      var builds = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<Settings>(
            valueListenable: store.listenable,
            builder: (context, settings, _) {
              builds++;
              return Text(settings.accentId);
            },
          ),
        ),
      );
      expect(find.text('blurple'), findsOneWidget);

      await store.setAccent('rose');
      await tester.pump();

      expect(builds, 2);
      expect(find.text('rose'), findsOneWidget);
    });
  });

  group('palette', () {
    test('every offered accent and ground resolves', () {
      for (final option in Nocturne.accents) {
        expect(Nocturne.accentById(option.id), option.color);
      }
      for (final option in Nocturne.grounds) {
        expect(Nocturne.groundById(option.id), option.color);
      }
    });

    test('an id written by an older version falls back', () {
      // Rather than throwing on a value this build no longer offers.
      expect(Nocturne.accentById('chartreuse'), Nocturne.accents.first.color);
      expect(Nocturne.groundById('nope'), Nocturne.grounds.first.color);
    });

    test('the theme is built from the chosen colours', () {
      final theme = Nocturne.themeFor(
        accent: const Color(0xFF4FB3A7),
        ground: const Color(0xFF000000),
      );

      expect(theme.colorScheme.primary, const Color(0xFF4FB3A7));
      expect(theme.colorScheme.surface, const Color(0xFF000000));
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
    });

    test('panels stay visible against a pure black ground', () {
      final theme = Nocturne.themeFor(
        accent: Nocturne.accent,
        ground: const Color(0xFF000000),
      );

      expect(
        theme.colorScheme.surfaceContainerHighest,
        isNot(const Color(0xFF000000)),
        reason: 'a card has to read as raised even on black',
      );
    });

    test('carries the scaling factor on the theme', () {
      final theme = Nocturne.themeFor(
        accent: Nocturne.accent,
        ground: Nocturne.bg,
        uiScale: 1.15,
      );

      expect(theme.extension<TvChrome>()?.uiScale, 1.15);
    });

    test('carries the focus-glow choice on the theme', () {
      final on = Nocturne.themeFor(
        accent: Nocturne.accent,
        ground: Nocturne.bg,
      );
      final off = Nocturne.themeFor(
        accent: Nocturne.accent,
        ground: Nocturne.bg,
        focusGlow: false,
      );

      expect(on.extension<TvChrome>()?.focusGlow, isTrue);
      expect(off.extension<TvChrome>()?.focusGlow, isFalse);
    });
  });

  group('derived shades', () {
    testWidgets('follow whichever accent was chosen', (tester) async {
      late Color accent;
      late Color tint;
      late Color soft;

      await tester.pumpWidget(
        MaterialApp(
          theme: Nocturne.themeFor(
            accent: const Color(0xFFD9A441),
            ground: Nocturne.bg,
          ),
          home: Builder(
            builder: (context) {
              accent = context.accent;
              tint = context.accentTint;
              soft = context.accentSoft;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(accent, const Color(0xFFD9A441));
      // Mixed towards the ground and the text respectively, so neither lands
      // back on the base colour.
      expect(tint, isNot(accent));
      expect(soft, isNot(accent));
    });

    testWidgets('the scaling factor multiplies every design measurement', (
      tester,
    ) async {
      double? px;

      Future<double> pxAt(double uiScale) async {
        await tester.pumpWidget(
          MaterialApp(
            // A fresh key: MaterialApp animates a theme change, and without
            // this the second reading lands mid-lerp between the two scales.
            key: ValueKey(uiScale),
            theme: Nocturne.themeFor(
              accent: Nocturne.accent,
              ground: Nocturne.bg,
              uiScale: uiScale,
            ),
            home: Builder(
              builder: (context) {
                px = context.px(100);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        return px!;
      }

      final normal = await pxAt(1);
      final large = await pxAt(1.3);

      expect(large, closeTo(normal * 1.3, 0.001));
    });

    testWidgets('scaling defaults to 1 with no theme extension', (
      tester,
    ) async {
      late double px;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              px = context.px(100);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      // 100 design pixels on the tester's 800-wide surface, unscaled.
      expect(px, closeTo(100 * 800 / 1920, 0.001));
    });

    testWidgets('focus glow defaults to on with no theme extension', (
      tester,
    ) async {
      late bool glow;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              glow = context.focusGlow;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(glow, isTrue);
    });
  });
}
