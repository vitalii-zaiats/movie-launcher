import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/features/storage/file_browser_screen.dart';
import 'package:launcher/platform/absent_box.dart';
import 'package:launcher/platform/android_box.dart';
import 'package:launcher/platform/box.dart';
import 'package:launcher/platform/box_for_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // These run on the host, where the platform half is the absent one. They are
  // about the Android channel, so they ask for it by name rather than relying
  // on where the test happens to be running.
  setUpAll(() => platformBox = const AndroidBox());
  tearDownAll(() => platformBox = const AbsentBox());

  group('what a file is', () {
    BoxFile named(String name) => BoxFile(
      name: name,
      path: '/storage/emulated/0/$name',
      isDirectory: false,
      bytes: 1,
      modified: DateTime(2026),
    );

    test('reads the extension off the name', () {
      expect(named('Фільм.MKV').extension, 'mkv');
      expect(named('archive.tar.gz').extension, 'gz');
      expect(named('README').extension, '', reason: 'no dot, no extension');
      expect(named('.hidden').extension, '', reason: 'a leading dot is a name');
    });

    test('knows what the launcher can play itself', () {
      expect(named('film.mkv').isPlayable, isTrue);
      expect(named('film.mkv').isVideo, isTrue);
      expect(named('song.flac').isPlayable, isTrue);
      expect(named('song.flac').isVideo, isFalse);
      expect(named('photo.jpg').isPlayable, isFalse);
    });

    test('and what belongs to the system installer', () {
      expect(named('app.apk').isApk, isTrue);
      expect(named('app.apk').isPlayable, isFalse);
    });
  });

  group('browsing', () {
    const channel = MethodChannel('tv.kinostrain/launcher');

    late Map<String, List<Map<String, Object?>>> tree;
    late bool allowed;
    late int requests;
    late List<String> opened;

    Map<String, Object?> entry(
      String name, {
      String parent = '/root',
      bool dir = false,
      int size = 0,
    }) => {
      'name': name,
      'path': '$parent/$name',
      'dir': dir,
      'size': size,
      'modified': DateTime(2026, 8, 21).millisecondsSinceEpoch,
    };

    setUp(() {
      allowed = true;
      requests = 0;
      opened = [];
      tree = {
        '/root': [entry('Movies', dir: true), entry('note.txt', size: 1024)],
        '/root/Movies': [entry('film.mkv', parent: '/root/Movies', size: 2048)],
      };

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'canReadFiles':
                return allowed;
              case 'requestReadFiles':
                requests++;
                allowed = true;
                return true;
              case 'listDir':
                return tree[call.arguments as String] ?? const [];
              case 'openFile':
                opened.add(call.arguments as String);
                return true;
              default:
                return null;
            }
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FileBrowserScreen(label: 'Внутрішня', root: '/root'),
        ),
      );
      // The focus glow pulses for as long as a row is focused, so these pump a
      // fixed span rather than settling.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('lists what the drive holds', (tester) async {
      await open(tester);

      expect(find.text('Movies'), findsOneWidget);
      expect(find.text('note.txt'), findsOneWidget);
      expect(find.textContaining('Внутрішня'), findsOneWidget);
    });

    testWidgets('OK on a folder walks into it', (tester) async {
      await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('film.mkv'), findsOneWidget);
      expect(find.text('note.txt'), findsNothing);
      expect(
        find.textContaining('Movies'),
        findsOneWidget,
        reason: 'the trail says where you are',
      );
    });

    testWidgets('BACK walks up before it leaves', (tester) async {
      await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('film.mkv'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('note.txt'), findsOneWidget);
      expect(
        find.text('film.mkv'),
        findsNothing,
        reason: 'one level up, not out of the screen',
      );
    });

    testWidgets('an empty directory says so', (tester) async {
      tree['/root'] = const [];
      await open(tester);

      expect(find.text('Тут порожньо'), findsOneWidget);
    });

    testWidgets('without permission it asks instead of listing', (
      tester,
    ) async {
      allowed = false;
      await open(tester);

      expect(find.text('Потрібен доступ до файлів'), findsOneWidget);
      expect(find.text('Movies'), findsNothing);
    });

    testWidgets('and lists once the permission is given', (tester) async {
      allowed = false;
      await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(requests, 1);
      expect(find.text('Movies'), findsOneWidget);
    });
  });
}
