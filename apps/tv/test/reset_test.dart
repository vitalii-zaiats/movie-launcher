import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/data/library_store.dart';
import 'package:launcher/data/onboarding_store.dart';
import 'package:launcher/data/playlist_store.dart';
import 'package:launcher/data/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What "Скинути лаунчер" does, exercised through the same four stores the
/// screen touches and in the same order.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LibraryStore library;
  late PlaylistStore playlists;
  late SettingsStore settings;
  late OnboardingStore onboarding;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    library = await LibraryStore.open();
    playlists = await PlaylistStore.open();
    settings = await SettingsStore.open();
    onboarding = await OnboardingStore.open();
  });

  /// Puts something in every store, the way a box in use would look.
  Future<void> useTheBox() async {
    await library.saveProgress(
      WatchProgress(
        slug: 'film',
        position: const Duration(minutes: 20),
        duration: const Duration(minutes: 100),
        updatedAt: DateTime(2026, 8, 21),
      ),
    );
    await library.toggleSaved('saved-film');

    final playlist = await playlists.create('Вечірні');
    await playlists.toggle(playlist.id, 'film');

    await settings.setAccent('teal');
    await settings.setUiScale(1.3);
    await settings.toggleRail('anime');

    await onboarding.save(
      const OnboardingState(
        completed: true,
        account: AccountMode.guest,
        support: SupportChoice.bandwidth,
        bandwidthConsent: true,
      ),
    );
  }

  Future<void> reset() async {
    await library.clear();
    await playlists.clear();
    await settings.clear();
    await onboarding.reset();
  }

  test('a used box has something in every store', () async {
    await useTheBox();

    expect(library.continueWatching(), isNotEmpty);
    expect(library.myList(), isNotEmpty);
    expect(playlists.all, isNotEmpty);
    expect(settings.value.accentId, 'teal');
    expect(onboarding.read().completed, isTrue);
  });

  test('reset empties all of it', () async {
    await useTheBox();

    await reset();

    expect(library.continueWatching(), isEmpty);
    expect(library.myList(), isEmpty);
    expect(playlists.all, isEmpty);
    expect(onboarding.read().support, SupportChoice.none);
  });

  test('the look goes back to what the design was drawn in', () async {
    await useTheBox();

    await reset();

    expect(settings.value.accentId, 'blurple');
    expect(settings.value.groundId, 'nocturne');
    expect(settings.value.uiScale, 1);
    expect(settings.value.idleMinutes, 8);
    expect(settings.value.focusGlow, isTrue);
    expect(
      settings.value.hiddenRails,
      isEmpty,
      reason: 'every home row comes back with the rest of the defaults',
    );
  });

  test('consent to share the connection is withdrawn too', () async {
    await useTheBox();
    expect(onboarding.read().isSharingBandwidth, isTrue);

    await reset();

    expect(onboarding.read().bandwidthConsent, isFalse);
    expect(onboarding.read().isSharingBandwidth, isFalse);
  });

  test('the box lands back in setup', () async {
    await useTheBox();
    expect(onboarding.completedListenable.value, isTrue);

    await reset();

    expect(
      onboarding.completedListenable.value,
      isFalse,
      reason: 'the app listens to this, and re-enters the wizard on it',
    );
  });

  test('nothing survives a restart', () async {
    await useTheBox();
    await reset();

    final library2 = await LibraryStore.open();
    final playlists2 = await PlaylistStore.open();
    final settings2 = await SettingsStore.open();
    final onboarding2 = await OnboardingStore.open();

    expect(library2.continueWatching(), isEmpty);
    expect(playlists2.all, isEmpty);
    expect(settings2.value.accentId, 'blurple');
    expect(onboarding2.read().completed, isFalse);
  });

  test('the stores that drive the interface announce the wipe', () async {
    await useTheBox();
    var settingsNotified = 0;
    var playlistsNotified = 0;
    settings.listenable.addListener(() => settingsNotified++);
    playlists.listenable.addListener(() => playlistsNotified++);

    await reset();

    expect(settingsNotified, 1);
    expect(playlistsNotified, 1);
  });

  test('resetting an untouched box is harmless', () async {
    await reset();

    expect(library.continueWatching(), isEmpty);
    expect(playlists.all, isEmpty);
    expect(onboarding.read().completed, isFalse);
  });
}
