import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:fdroid/fdroid.dart';
import 'package:http/http.dart' as http;
import 'package:iptv/iptv.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:kinostrain_api_http/kinostrain_api_http.dart';
import 'package:sweet_tv/sweet_tv.dart';

import 'data/apk_downloader.dart';
import 'data/camera_store.dart';
import 'data/doh_network.dart';
import 'data/iptv_store.dart';
import 'data/library_store.dart';
import 'data/network_probe.dart';
import 'data/onboarding_store.dart';
import 'data/pinned_apps_store.dart';
import 'data/playlist_store.dart';
import 'data/settings_store.dart';
import 'data/stream_resolver.dart';
import 'data/steam_store.dart';
import 'data/sweet_tv_store.dart';
import 'features/onboarding/onboarding_cubit.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'shell.dart';
import 'theme/nocturne.dart';

/// Owns everything that outlives a screen and hands it to the tree.
class LauncherApp extends StatefulWidget {
  const LauncherApp({
    required this.library,
    required this.settings,
    required this.onboarding,
    required this.playlists,
    required this.iptv,
    required this.sweet,
    required this.steam,
    required this.cameras,
    required this.pinnedApps,
    super.key,
  });

  final LibraryStore library;
  final SettingsStore settings;
  final OnboardingStore onboarding;
  final PlaylistStore playlists;
  final IptvStore iptv;
  final SweetTvStore sweet;
  final SteamStore steam;
  final CameraStore cameras;
  final PinnedAppsStore pinnedApps;

  @override
  State<LauncherApp> createState() => _LauncherAppState();
}

class _LauncherAppState extends State<LauncherApp> {
  // The transport is chosen here, at the edge — the client, the cubits and the
  // screens all stay independent of which HTTP library is in use.
  late final KinostrainApi _api = KinostrainApi(transport: HttpTransport());

  /// Names looked up over HTTPS, when the owner leaves that on.
  ///
  /// Built once and shared: the resolver's cache is the point, and one per
  /// client would ask again for every host on every screen.
  late final DohNetwork _doh = DohNetwork();

  /// The ashdi player page, which is the request that fails first on a network
  /// that interferes with anything.
  late final StreamResolver _streams = StreamResolver(
    client: widget.settings.value.useDoh ? _doh.client() : null,
  );
  late final NetworkProbe _probe = NetworkProbe(api: _api);

  late final http.Client _http = http.Client();

  /// Playlists already fetched this session, with the time they arrived.
  ///
  /// The home row and the ТБ screen ask for the same lists, and a channel list
  /// is a few hundred kilobytes that changes maybe weekly — refetching it on
  /// every glance at the home screen would be the slowest thing the launcher
  /// does. Only successes land here, so a failed list is retried.
  final _playlists = <Uri, (DateTime, String)>{};

  static const _playlistFreshFor = Duration(minutes: 30);

  late final IptvLoader _iptvLoader = IptvLoader(
    fetch: (url) async {
      if (_playlists[url] case (
        final at,
        final body,
      ) when DateTime.now().difference(at) < _playlistFreshFor) {
        return body;
      }

      final response = await _http
          .get(url)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw IptvException('список відповів ${response.statusCode}', url: url);
      }
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      _playlists[url] = (DateTime.now(), body);
      return body;
    },
  );

  /// The catalogue of installable apps.
  ///
  /// Its pages are HTML, so the fetcher hands back decoded text; everything
  /// about which host and which language lives in `FdroidSite`.
  late final FdroidClient _fdroid = FdroidClient(
    fetch: (url) async {
      final response = await _http
          .get(url, headers: const {'Accept': 'text/html'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw FdroidException(
          'каталог відповів ${response.statusCode}',
          url: url,
        );
      }
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    },
  );

  late final ApkDownloader _apks = ApkDownloader();

  /// sweet.tv's free channels.
  ///
  /// The UUID comes from the store rather than being made here: it is this
  /// box's standing identity, and a new one per launch would look to the
  /// service like a new device each time.
  late final SweetTvClient _sweetTv = SweetTvClient(
    device: SweetDevice(uuid: widget.sweet.uuid),
    send: (request) async {
      final response = request.method == 'POST'
          ? await _http
                .post(request.url, headers: request.headers, body: request.body)
                .timeout(const Duration(seconds: 20))
          : await _http
                .get(request.url, headers: request.headers)
                .timeout(const Duration(seconds: 20));

      // Bytes, not `body`: the service answers `application/json` with no
      // charset, and `http` falls back to latin-1 for those.
      return SweetTvResponse.bytes(
        statusCode: response.statusCode,
        bodyBytes: response.bodyBytes,
      );
    },
  );

  @override
  void dispose() {
    _doh.close();
    _apks.close();
    _api.close();
    _streams.close();
    _probe.close();
    _http.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<KinostrainApi>.value(value: _api),
        RepositoryProvider<LibraryStore>.value(value: widget.library),
        RepositoryProvider<StreamResolver>.value(value: _streams),
        RepositoryProvider<SettingsStore>.value(value: widget.settings),
        RepositoryProvider<OnboardingStore>.value(value: widget.onboarding),
        RepositoryProvider<PlaylistStore>.value(value: widget.playlists),
        RepositoryProvider<IptvStore>.value(value: widget.iptv),
        RepositoryProvider<SweetTvStore>.value(value: widget.sweet),
        RepositoryProvider<SteamStore>.value(value: widget.steam),
        RepositoryProvider<CameraStore>.value(value: widget.cameras),
        RepositoryProvider<SweetTvClient>.value(value: _sweetTv),
        RepositoryProvider<PinnedAppsStore>.value(value: widget.pinnedApps),
        // The playlist package makes no requests of its own; this is the one
        // place a network stack is handed to it.
        RepositoryProvider<IptvLoader>.value(value: _iptvLoader),
        RepositoryProvider<FdroidClient>.value(value: _fdroid),
        RepositoryProvider<ApkDownloader>.value(value: _apks),
        // No endpoint for curated collections yet. Swapping this one binding
        // for a real implementation is the whole of that work on this side.
        RepositoryProvider<PublicPlaylists>.value(
          value: PublicPlaylists.unavailable,
        ),
      ],
      // The theme is built from the settings, so listening to them here is
      // what repaints the whole interface when a colour is picked.
      child: ValueListenableBuilder<Settings>(
        valueListenable: widget.settings.listenable,
        builder: (context, settings, _) => MaterialApp(
          title: 'Kinostrain',
          debugShowCheckedModeBanner: false,
          theme: Nocturne.themeFor(
            accent: Nocturne.accentById(settings.accentId),
            ground: Nocturne.groundById(settings.groundId),
            focusGlow: settings.focusGlow,
            uiScale: settings.uiScale,
            pointer: settings.pointer,
          ),
          locale: const Locale('uk'),
          supportedLocales: const [Locale('uk'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // Listened to rather than read once, so "set up again" in settings
          // puts the box back into the flow without a restart.
          home: ValueListenableBuilder<bool>(
            valueListenable: widget.onboarding.completedListenable,
            builder: (context, completed, _) => completed
                ? const LauncherShell()
                : BlocProvider(
                    create: (context) => OnboardingCubit(
                      widget.onboarding,
                      _probe,
                      widget.settings,
                      widget.sweet,
                      widget.iptv,
                      widget.steam,
                    ),
                    child: const OnboardingScreen(),
                  ),
          ),
        ),
      ),
    );
  }
}
