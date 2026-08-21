import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/camera_store.dart';
import 'data/iptv_store.dart';
import 'data/steam_store.dart';
import 'data/sweet_tv_store.dart';
import 'data/library_store.dart';
import 'data/onboarding_store.dart';
import 'data/pinned_apps_store.dart';
import 'data/playlist_store.dart';
import 'data/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // A launcher owns the whole panel; there are no system bars over a home
  // screen, and nothing here rotates.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
  ]);

  // Read before the first frame: the home screen's "Continue watching" rail is
  // part of that frame, and a launcher that redraws itself a moment after it
  // appears looks broken.
  final library = await LibraryStore.open();
  final settings = await SettingsStore.open();
  final onboarding = await OnboardingStore.open();
  final playlists = await PlaylistStore.open();
  final iptv = await IptvStore.open();
  final sweet = await SweetTvStore.open();
  final steam = await SteamStore.open();
  final cameras = await CameraStore.open();
  final pinnedApps = await PinnedAppsStore.open();

  runApp(
    LauncherApp(
      library: library,
      settings: settings,
      onboarding: onboarding,
      playlists: playlists,
      iptv: iptv,
      sweet: sweet,
      steam: steam,
      cameras: cameras,
      pinnedApps: pinnedApps,
    ),
  );
}
