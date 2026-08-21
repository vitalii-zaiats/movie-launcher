import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/data/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LibraryStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await LibraryStore.open();
  });

  WatchProgress progress(
    String slug, {
    required int seconds,
    int ofSeconds = 6000,
    DateTime? at,
  }) => WatchProgress(
    slug: slug,
    position: Duration(seconds: seconds),
    duration: Duration(seconds: ofSeconds),
    updatedAt: at ?? DateTime(2026, 8, 20),
  );

  group('progress', () {
    test('keeps a title somebody is part way through', () async {
      await store.saveProgress(progress('film', seconds: 1800));

      final entries = store.continueWatching();
      expect(entries, hasLength(1));
      expect(entries.single.slug, 'film');
      expect(entries.single.fraction, closeTo(0.3, 0.001));
    });

    test('ignores a title barely started', () async {
      // Under a minute is somebody checking what it is, not watching it.
      await store.saveProgress(progress('film', seconds: 20));

      expect(store.continueWatching(), isEmpty);
      expect(store.progressFor('film'), isNull);
    });

    test('drops a title watched to the credits', () async {
      await store.saveProgress(progress('film', seconds: 5900));

      expect(
        store.continueWatching(),
        isEmpty,
        reason: 'the last few minutes are credits, not a pause',
      );
    });

    test('replaces an earlier position for the same title', () async {
      await store.saveProgress(progress('film', seconds: 1200));
      await store.saveProgress(progress('film', seconds: 2400));

      final entries = store.continueWatching();
      expect(entries, hasLength(1));
      expect(entries.single.position, const Duration(seconds: 2400));
    });

    test('orders the rail by when it was last touched', () async {
      await store.saveProgress(
        progress('older', seconds: 1200, at: DateTime(2026, 8, 1)),
      );
      await store.saveProgress(
        progress('newer', seconds: 1200, at: DateTime(2026, 8, 19)),
      );

      expect(store.continueWatching().map((entry) => entry.slug), [
        'newer',
        'older',
      ]);
    });

    test('remembers where in a series somebody was', () async {
      await store.saveProgress(
        WatchProgress(
          slug: 'show',
          position: const Duration(minutes: 12),
          duration: const Duration(minutes: 45),
          updatedAt: DateTime(2026, 8, 20),
          season: 2,
          episode: 5,
        ),
      );

      final entry = store.progressFor('show')!;
      expect(entry.season, 2);
      expect(entry.episode, 5);
    });

    test('clearProgress removes just that title', () async {
      await store.saveProgress(progress('a', seconds: 1200));
      await store.saveProgress(progress('b', seconds: 1200));

      await store.clearProgress('a');

      expect(store.continueWatching().map((e) => e.slug), ['b']);
    });

    test('survives a row it cannot read', () async {
      SharedPreferences.setMockInitialValues({
        'watch.progress': ['not json at all'],
      });
      final store = await LibraryStore.open();

      expect(store.continueWatching(), isEmpty);
      // And still writes.
      await store.saveProgress(progress('film', seconds: 1200));
      expect(store.continueWatching(), hasLength(1));
    });
  });

  group('my list', () {
    test('toggles on and off, newest first', () async {
      expect(await store.toggleSaved('a'), isTrue);
      expect(await store.toggleSaved('b'), isTrue);

      expect(store.myList(), ['b', 'a']);
      expect(store.isSaved('a'), isTrue);

      expect(await store.toggleSaved('a'), isFalse);
      expect(store.myList(), ['b']);
      expect(store.isSaved('a'), isFalse);
    });
  });
}
