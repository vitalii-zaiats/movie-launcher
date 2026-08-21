import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/data/camera_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CameraStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CameraStore.open();
  });

  group('one camera', () {
    test('knows whether the player can take it', () {
      const rtsp = Camera(name: 'Двір', url: 'rtsp://10.0.0.5:554/stream1');
      const http = Camera(name: 'Двір', url: 'http://10.0.0.5/video.mjpg');

      expect(rtsp.isRtsp, isTrue);
      expect(
        http.isRtsp,
        isFalse,
        reason: 'nothing here decodes MJPEG, and the tile says so',
      );
    });

    test('the scheme is matched whatever the case', () {
      const shouty = Camera(name: 'x', url: 'RTSP://10.0.0.5/a');

      expect(shouty.isRtsp, isTrue);
    });

    test('hides the password, because this is on a television', () {
      const camera = Camera(
        name: 'Двір',
        url: 'rtsp://admin:hunter2@10.0.0.5:554/Streaming/Channels/101',
      );

      expect(camera.safeUrl, isNot(contains('hunter2')));
      expect(camera.safeUrl, isNot(contains('admin')));
      expect(camera.safeUrl, contains('10.0.0.5'));
      expect(camera.safeUrl, startsWith('rtsp://'));
    });

    test('an address with no credentials is left alone', () {
      const camera = Camera(name: 'Двір', url: 'rtsp://10.0.0.5:554/a');

      expect(camera.safeUrl, camera.url);
    });

    test('an @ in the path is not mistaken for credentials', () {
      const camera = Camera(name: 'x', url: 'rtsp://10.0.0.5/a@b');

      expect(
        camera.safeUrl,
        contains('10.0.0.5'),
        reason: 'the host must survive whatever is after it',
      );
    });
  });

  group('the list', () {
    const first = Camera(name: 'Двір', url: 'rtsp://10.0.0.5/a');
    const second = Camera(name: 'Ворота', url: 'rtsp://10.0.0.6/a');

    test('starts empty', () {
      expect(store.isEmpty, isTrue);
      expect(store.cameras, isEmpty);
    });

    test('keeps what was added, in order', () async {
      await store.add(first);
      await store.add(second);

      expect(store.cameras.map((c) => c.name), ['Двір', 'Ворота']);
      expect(store.isEmpty, isFalse);
    });

    test('the address is the identity, so one camera is one tile', () async {
      await store.add(first);
      await store.add(Camera(name: 'Двір (нова назва)', url: first.url));

      expect(store.cameras, hasLength(1));
      expect(store.cameras.single.name, 'Двір (нова назва)');
    });

    test('removing takes only that one', () async {
      await store.add(first);
      await store.add(second);

      await store.remove(first);

      expect(store.cameras.single.url, second.url);
    });

    test('survives a restart', () async {
      await store.add(first);
      await store.add(second);

      final reopened = await CameraStore.open();

      expect(reopened.cameras, hasLength(2));
      expect(reopened.cameras.first.url, first.url);
    });

    test('a row an older build wrote is dropped, not fatal', () async {
      SharedPreferences.setMockInitialValues({
        'cameras': ['not json at all', '{"name":"Двір","url":"rtsp://a/b"}'],
      });

      final reopened = await CameraStore.open();

      expect(reopened.cameras, hasLength(1));
    });

    test('a row with no address is not a camera', () async {
      SharedPreferences.setMockInitialValues({
        'cameras': ['{"name":"Двір"}', '{"name":"Ок","url":"rtsp://a/b"}'],
      });

      final reopened = await CameraStore.open();

      expect(reopened.cameras, hasLength(1));
      expect(reopened.cameras.single.name, 'Ок');
    });

    test('the screen hears about a change', () async {
      var told = 0;
      store.listenable.addListener(() => told++);

      await store.add(first);
      await store.remove(first);

      expect(told, 2);
    });

    test('clear empties it', () async {
      await store.add(first);

      await store.clear();

      expect(store.isEmpty, isTrue);
      expect((await CameraStore.open()).cameras, isEmpty);
    });
  });
}
