import 'dart:io';

import 'package:fdroid/fdroid.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/platform/absent_box.dart';
import 'package:launcher/platform/android_box.dart';
import 'package:launcher/platform/box_for_platform.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:launcher/data/apk_downloader.dart';
import 'package:launcher/features/fdroid/install_cubit.dart';

import 'support/fake_fdroid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => platformBox = const AndroidBox());
  tearDownAll(() => platformBox = const AbsentBox());

  const channel = MethodChannel('tv.kinostrain/launcher');

  late Directory staging;
  late FakeCatalogue catalogue;
  late FdroidClient client;
  late List<String> abis;
  late bool allowed;
  late List<String> installed;

  /// Stands in for the Android half: the two answers that decide what the
  /// screen can do, and a record of what it was asked to install.
  void mockBox() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'abis':
              return abis;
            case 'canInstall':
              return allowed;
            case 'requestInstall':
              allowed = true;
              return true;
            case 'stagingDir':
              return staging.path;
            case 'install':
              installed.add(call.arguments as String);
              return true;
            default:
              return null;
          }
        });
  }

  setUp(() {
    staging = Directory.systemTemp.createTempSync('apk');
    catalogue = FakeCatalogue();
    client = FdroidClient(fetch: catalogue.call);
    abis = ['arm64-v8a', 'armeabi-v7a'];
    allowed = true;
    installed = [];
    mockBox();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (staging.existsSync()) staging.deleteSync(recursive: true);
  });

  /// A downloader that answers every URL with [bytes].
  ApkDownloader serving(List<int> bytes, {int status = 200, int? claim}) =>
      ApkDownloader(
        client: MockClient.streaming((request, body) async {
          return StreamedResponse(
            Stream.value(bytes),
            status,
            contentLength: claim ?? bytes.length,
          );
        }),
      );

  group('choosing a build', () {
    test('takes the one this box can run, not the suggested one', () async {
      final cubit = InstallCubit(client, serving(const []), vlcApp);

      await cubit.look();

      expect(cubit.state.phase, InstallPhase.ready);
      expect(cubit.state.release?.abis, ['arm64-v8a']);
      expect(
        cubit.state.release?.suggested,
        isFalse,
        reason: 'the suggested build is x86_64 and would not install',
      );
    });

    test('a box with no matching build is told so', () async {
      abis = ['mips'];
      final cubit = InstallCubit(client, serving(const []), vlcApp);

      await cubit.look();

      expect(cubit.state.phase, InstallPhase.unsupported);
      expect(cubit.state.error, contains('mips'));
    });

    test('an app the catalogue does not have fails readably', () async {
      final cubit = InstallCubit(
        client,
        serving(const []),
        const FdroidApp(packageName: 'nope.nope', name: 'Nope'),
      );

      await cubit.look();

      expect(cubit.state.phase, InstallPhase.failed);
      expect(cubit.state.error, isNotNull);
    });

    test('surfaces that the box has not allowed installs yet', () async {
      allowed = false;
      final cubit = InstallCubit(client, serving(const []), vlcApp);

      await cubit.look();

      expect(cubit.state.needsPermission, isTrue);
    });

    test('granting the permission clears the notice', () async {
      allowed = false;
      final cubit = InstallCubit(client, serving(const []), vlcApp);
      await cubit.look();

      await cubit.grantPermission();

      expect(cubit.state.needsPermission, isFalse);
    });
  });

  group('downloading', () {
    test('lands a file and hands it to the system installer', () async {
      final bytes = Uint8List.fromList(List.filled(2048, 7));
      final cubit = InstallCubit(client, serving(bytes), vlcApp);
      await cubit.look();

      await cubit.download();

      expect(cubit.state.phase, InstallPhase.handedOver);
      expect(installed, hasLength(1));
      expect(installed.single, endsWith('org.videolan.vlc_13070106.apk'));
      expect(File(installed.single).lengthSync(), bytes.length);
    });

    test('reports progress against what the server promised', () async {
      final cubit = InstallCubit(
        client,
        serving(Uint8List.fromList(List.filled(1000, 0))),
        vlcApp,
      );
      await cubit.look();

      final seen = <double?>[];
      final sub = cubit.stream.listen((state) => seen.add(state.fraction));
      await cubit.download();
      await sub.cancel();

      expect(seen.where((f) => f != null), isNotEmpty);
      expect(seen.last, 1.0);
    });

    test('a truncated download is refused rather than installed', () async {
      final cubit = InstallCubit(
        client,
        // The server promises twice what it sends.
        serving(Uint8List.fromList(List.filled(500, 0)), claim: 1000),
        vlcApp,
      );
      await cubit.look();

      await cubit.download();

      expect(cubit.state.phase, InstallPhase.ready);
      expect(cubit.state.error, contains('обірвалося'));
      expect(installed, isEmpty);
      expect(
        staging.listSync(),
        isEmpty,
        reason: 'the part-file must not be left behind to be appended to',
      );
    });

    test('a refusing mirror comes back as a message', () async {
      final cubit = InstallCubit(
        client,
        serving(const [], status: 404),
        vlcApp,
      );
      await cubit.look();

      await cubit.download();

      expect(cubit.state.phase, InstallPhase.ready);
      expect(cubit.state.error, contains('404'));
      expect(installed, isEmpty);
    });
  });
}
