# Working in this repo

Monorepo for a kinostrain.com client stack: a transport-agnostic API client, an
ashdi stream resolver, a phone app and an Android TV launcher.

## Commands

Dart [pub workspaces](https://dart.dev/tools/pub/workspaces) — no melos. One
resolution, one lockfile at the root.

```bash
dart pub get          # resolves every member at once, from the root
dart analyze          # the whole workspace
dart format .

cd packages/kinostrain_api      && dart test
cd packages/kinostrain_api_http && dart test
cd packages/ashdi_finder        && dart test
cd packages/iptv               && dart test
cd packages/fdroid             && dart test
cd packages/sweet_tv           && dart test
cd packages/steam_discovery    && dart test
cd packages/ftp_server         && dart test
cd packages/hls                && dart test
cd packages/doh                && dart test
cd apps/mobile && flutter test
cd apps/tv     && flutter test          # then `flutter run -d <device>`
```

`dart analyze` at the root must be clean before anything is called done.

## Non-negotiables

**The core package performs no I/O.** `kinostrain_api` defines
`KinostrainTransport` and never imports an HTTP library. `kinostrain_api_http`
is the adapter; a dio one would be another. Same shape in `ashdi_finder`, which
takes an `AshdiFetcher`. This is a standing preference, not an accident — put
third-party infrastructure behind an interface in shared packages.

**Only verified field shapes.** Every model reflects what actually appeared in
captured traffic (`docs/har/`, fixtures in `test/fixtures/`). Anything
unverified is documented as such in the dartdoc rather than guessed at. When
new API behaviour turns up, capture a fixture from the live API and test
against it.

## API quirks that cost time

These are all real, all discovered the hard way, and all easy to trip over
again.

- **Seasons are lazy.** `/content/{slug}` lists every season a series has but
  fills in exactly one. The rest arrive from `/content/{slug}?season=N`. An
  empty season means *not fetched*, never *nothing to watch* — that is what
  `Season.isLoaded` is for.
- **Serials key players by episode.** A film's `playerData` is
  `{provider: [sources]}`; a series' is `{"1": {provider: [sources]}}`. Both
  land behind `Season.sourcesFor(provider, episode:)`.
- **`/search` exists** — `?q=<query>&limit=<n>`, no pagination, no `meta`,
  nothing below two characters. It was not in the original capture.
- **UTF-8 must be decoded explicitly.** The API answers `application/json`
  with no charset, so `http`'s `response.body` falls back to latin-1 and
  mangles every Cyrillic title. Transports hand over bytes; the client decodes.
- **CORS is pinned** to `https://kinostrain.com`, so Flutter web needs a proxy.
  Native targets are unaffected.
- **ashdi wants a Referer.** The player page serves something else without it.

## sweet.tv quirks

Endpoints are written up in `docs/SWEET_TV.md`; these are the ones that shape
the code.

- **A stream URL is a lease, not an address.** `OpenStream` answers with a
  session in the query, on an ad-stitching host, and says
  `update_interval: 300`. `TvCubit.streamUrl` asks again on every open; nothing
  stores it. This is why sweet.tv could not just be another `IptvChannel` —
  that model *is* a URL.
- **The identity is a UUID the box invents.** No account, no registration. It
  lives in `SweetTvStore` and must survive restarts, or the service sees a new
  device every launch. `x-device` next to it is five numbers, not a name:
  `versionCode;type;subType;application;version`. The captured values are a web
  player's, and they work; what an Android TV build sends is not known.
- **`epg_now` comes free with the channel list.** A whole grid can say what is
  on without one request per channel. It carries no times — the schedule
  endpoint does, one small file per channel per day, which is what makes it
  reasonable to ask only for the channel being watched.
- **The stream must be taken over plain http, and that is not laziness.** The
  ad-stitching host answers https with a chain ending in the old *Go Daddy
  Class 2* root, signed with SHA-1. Android's `ChainStrengthAnalyzer` walks the
  chain as presented and rejects the lot — `CertificateException: Signature
  uses an insecure hash function` — even though a modern root sits in the same
  chain. curl on a desktop accepts it, so this looks fine from a terminal and
  fails on every box. The answer's own `http_stream` block carries host, port
  80 and path; `SweetStream.plainUrl` is built from it, and the scheme carries
  through the playlist — ask over http and the variants and segments come back
  http too.
- **Channel artwork is served over plain http.** Cleartext is already on for
  IPTV streams, so it loads; worth knowing before that setting is questioned.

## The platform seam

- **`Box` is an interface, and it is the whole platform surface.** 23 methods,
  one file. `AndroidBox` answers them through the method channel; `AbsentBox`
  answers empty or `false` for a machine that has no launcher half. Which one
  is used is decided once, in `box_for_platform.dart`.
- **Three quarters of the app never touches it.** Home, catalogue, details,
  player, TV, playlists, search and cameras know nothing about Android — 4,255
  lines out of 16,878 sit in files that import `Box`, and they are the apps
  row, the installer, storage, HDMI modes and the HOME handler.
- **Absence needs no error path.** The screens already hide what has nothing in
  it: no installed apps means no apps row, no volumes means no storage tab. So
  `AbsentBox` returns nothing rather than throwing, and a Raspberry Pi build
  simply does not grow the parts that belong to a set-top box.
- **`platformBox` is settable, and tests use that.** They run on the host,
  where the platform half is the absent one, so a test exercising the Android
  channel says `platformBox = const AndroidBox()` rather than depending on
  where it happens to be running.
- **The web build starts.** `flutter build web` produces a bundle that mounts
  and runs — `AbsentBox` hides the launcher parts and the rest comes up. What
  it does *not* do is work: the catalogue is CORS-pinned to kinostrain.com, and
  ashdi wants a `Referer` that a browser forbids setting, so resolving a stream
  client-side is impossible and needs a service rather than a proxy.
- **`dart:io` compiles for the web as a stub that throws when touched.** So the
  build succeeds and the app dies on its first frame — a worse failure than not
  building. `box_for_platform.dart` checks `kIsWeb` before reading `Platform`
  for exactly this reason, and anything else reaching for `dart:io` (the FTP
  server, the Steam scan, the APK download, the local file player) throws if a
  web build reaches it.
- **What still blocks Linux is the player, not the seam.** `video_player`
  supports `android ios macos web` and no Linux; a Raspberry Pi build needs a
  second playback implementation behind its own interface — `media_kit` is the
  obvious one.

## DNS over HTTPS

- **Off by default, because it breaks ashdi.** Resolving elsewhere and opening
  the socket to the address goes through `HttpClient.connectionFactory`, and on
  that path `ashdi.vip` answers `400` where an ordinary client gets `200` —
  measured both ways. The server holds many sites on one address, so the most
  likely cause is that the name never reaches the handshake. Not confirmed, and
  not worked around; the setting simply defaults to off.
- **It never was the fix for the box's playback trouble**, and turning it on
  by default cost an evening proving that. DNS had already been measured
  identical from three resolvers before it was added.

## Playback

- **ExoPlayer already caps quality to the screen.** `video_player_android`
  builds `DefaultTrackSelector(context)`, and the `Context` constructor sets
  viewport constraints to the physical display — a 720p box never selects the
  1080p variant. The quality picker in the player is control, not a fix for
  wasted bandwidth; that was never happening.
- **`packages/hls` reads the master playlist** so a quality can be chosen by
  hand. `Авто` stays the default: ExoPlayer changes track as the connection
  changes and a pinned variant cannot.
- **The attribute parser watches for the comma inside quotes.**
  `CODECS="avc1.42E01E,mp4a.40.2"` splits in half under a naive split, the same
  trap as `group-title` in the M3U parser.
- **A pointer is off by default.** Only an air mouse produces one; with the
  setting off `Focusable` builds no `MouseRegion` or `GestureDetector` at all,
  rather than installing dead handlers on every tile on screen.

## Finding devices on the network

- **Android drops broadcast datagrams without a multicast lock.** Over Ethernet
  they arrive anyway, so a wired box finds Steam and a wireless one finds
  nothing — which reads as a protocol bug for a whole evening. `Lan.kt` holds
  `WifiManager.MulticastLock` for the length of a scan and no longer.
- **Steam's `client_id` is a `uint64`, so a varint.** Sending it as a fixed64
  produces a packet Steam ignores in silence. Field numbers and framing in
  `packages/steam_discovery` come from
  [ihslib](https://github.com/mariotaku/ihslib), not from a capture — a host
  only broadcasts while Steam is *running*, so there was nothing to capture.
  `dart run steam_discovery:scan` checks it against a real one.
- **Steam Link is on Google Play only.** The F-Droid path cannot fetch it, so
  `Apps.store()` opens `market://` with the https store page as a fallback.
- **The Розваги tab keeps the two kinds apart on purpose.** Cloud gaming is
  somebody else's computer and a subscription; "Ігри поруч" is a machine in the
  house that answered a broadcast. A row that mixed them would promise the same
  thing twice at very different prices.
- **Xbox is not discovered and the web tiles do not pretend it is.** Remote
  Play from your own console works through Microsoft's own app, not a browser;
  `xbox.com/play` is Cloud Gaming, which is their servers and a subscription.
  `xbox.com/play/remote` redirects to `/play`, and `/remoteplay` is a help
  page. SmartGlass discovery (UDP 5050) is unwritten — the console never
  answered, and there is no reference implementation checked against.
- **A WebView inside Flutter has no D-pad.** As a platform view the arrow keys
  never reach the page: Flutter's focus traversal takes them first and walks
  the widget tree. `WebActivity.kt` is a plain Android activity with a plain
  `WebView`, which gets key events the way a browser does — spatial navigation,
  gamepad buttons and fullscreen video all work, and there is no focus fight to
  lose. `webview_flutter` was tried and removed.
- **Proxying a WebView is possible but not for a game stream.**
  `ProxyController` (androidx.webkit, HTTP/S only, with bypass rules) or
  `shouldInterceptRequest` (no POST bodies, no WebSockets, no WebRTC). A cloud
  game is WebRTC over UDP and goes past both.

## F-Droid quirks

- **There is no JSON search API.** `search.f-droid.org/api/search` is a 404 and
  always was; `f-droid.org/api/v1/packages/{id}` exists but carries version
  codes and nothing else — no name, no summary, no architecture. The index is
  the complete data, and it is **57 MB**. So `packages/fdroid` parses the
  search page and the app page, both of which are small and machine-generated.
  Fixtures under `packages/fdroid/test/fixtures/` are captured pages.
- **The suggested build is usually the wrong one.** F-Droid builds an APK per
  architecture and marks exactly one *suggested* for every device there is —
  for VLC that is x86_64, which a box refuses with
  `INSTALL_FAILED_NO_MATCHING_ABIS` after downloading all 47 MB.
  `FdroidPackage.bestFor(Build.SUPPORTED_ABIS)` is what picks correctly; an APK
  with no `nativecode` runs anywhere and is the fallback.
- **APK URLs are conventional**: `{repo}/{packageName}_{versionCode}.apk`. The
  page links them anyway, and that link is what the parser reads — the package
  id is recovered *from* the file name, since the page spells it nowhere else.
- **Installing needs the owner.** No third-party app installs another silently
  without Device Owner, which needs a factory-fresh box. The launcher stages
  the APK in `cacheDir/apk`, hands it over through a `FileProvider` (a `file://`
  URI has been refused since Android 7) and the system installer asks. On
  Android 8 and up `REQUEST_INSTALL_PACKAGES` also has a per-app switch the
  owner has to flip once — `canInstall()` is what reports it.

## TV app (`apps/tv`)

Every one of these has bitten this codebase at least once.

- **`context.px(n)` for every measurement off the design.** The artboards are
  1920 wide; a 1080p box usually reports 960 logical pixels. Raw numbers come
  out twice the size they should. The user's scaling setting rides on the same
  getter, so it reaches everything for free.
- **Text needs a `Material` ancestor.** Without one Flutter paints its yellow
  double-underlined debug style. Screens mounted straight into the shell's
  `Stack` (the ambient screen) need their own `Material`; screens behind a
  route get it from `Scaffold`.
- **Back goes to the root navigator.** The shell owns a nested `Navigator`, so
  without `NavigatorPopHandler` the remote's BACK does nothing on every screen
  it owns.
- **`clipBehavior: Clip.none` on scrollables.** A focused tile grows, and a
  clipping viewport shaves the accent ring off the ones at the edges. A
  viewport also clips at its own top edge whatever its slivers say — give the
  first row padding.
- **`RepositoryProvider` refuses a `Listenable`.** It cannot rebuild
  dependents, so being handed one throws at runtime. `SettingsStore` keeps its
  change signal on a separate `listenable` for exactly this reason.
- **A repeating animation breaks `pumpAndSettle`.** The focus glow pulses
  forever while focused; tests around it must `pump(Duration)` instead.
- **Sections are declared once too, in `core/nav_tab.dart`.** The top row was
  a list of strings and a `switch` on position, and inserting one in the middle
  sent every tab after it to the wrong screen — which is exactly what happened
  when Розваги was added. `Settings.hiddenTabs` follows the same
  store-what-is-hidden rule as the rows. `search` and `home` are not optional:
  one is where BACK lands, the other is the only way to reach a title whose row
  was switched off.
- **The banner is a setting, not a fixture.** `HomeHero` is slider, clock or
  nothing — named `HomeHero` because Flutter already has a `HeroMode` widget
  and the two collide on import. Anything but the slider means `HomeCubit`
  never calls `/slider` at all. The clock's blobs animate forever, so a widget
  test around them must `pump(Duration)`.
- **First run asks what to carry before it asks who you are.** The wizard
  writes straight into `SettingsStore`, `SweetTvStore`, `IptvStore` and
  `SteamStore` — there is no separate copy of the answers to keep in step, and
  settings show exactly what the wizard set. Answers are held in the cubit and
  written on "далі" rather than on each press: writing through would rebuild
  the whole app mid-wizard, since the theme listens to the same store.
- **Home rows are declared once, in `core/home_rails.dart`.** Settings store
  which are *hidden*, never which are shown, so a row added later turns up for
  everybody instead of staying invisible. A hidden row with a `ContentType` is
  a request `HomeCubit` never makes — the saving is the round trip, not the
  widget. The cubit outlives the app-wide rebuild that a settings change
  causes, so it listens to `SettingsStore.listenable` itself.

Colours come from `context.accent` / `context.ground` and friends, not from
`Nocturne.*` statics — the palette is chosen in settings and derived shades are
mixed from it. `Nocturne` still holds the neutrals and the defaults.

## Parked

**Dead and geo-blocked IPTV entries.** Public lists carry a large share of
both, and nothing checks a stream before the player tries it. A probe pass that
marks channels as unreachable would help; deciding how often to re-probe, and
where to keep the verdict, has not been done.

**Nothing here for now.** Sending files to the box is done — FTP, on the
storage screen. Browsing the drives is done too.

## Cameras

- **RTSP already works.** `video_player_android` bundles
  `media3-exoplayer-rtsp`, so an `rtsp://` URL goes through the same ExoPlayer
  as everything else — no extra dependency, no platform code. Checked in the
  plugin's own `build.gradle`, not assumed.
- **Nothing is discovered.** ONVIF would find cameras on the network, but every
  answer still has to become a stream path that differs per vendor and per
  firmware, and there is no camera here to check any of it against. Addresses
  are typed in.
- **The Камери tab appears only once a camera exists**, which is the one
  exception to the store-what-is-hidden rule — a box with no cameras is most
  boxes. The first one is added from settings, because the tab is not there
  yet to add it from.
- **One stream at a time.** Every live stream is a decoder and a box has two or
  three; a wall of cameras that stutters is worse than a list that does not.
- **`safeUrl` masks the authority only.** An `@` after the first `/` is part of
  the path, and masking up to it hides the host instead of the password — which
  is what the first version did, and what the test caught.

## Handing files to the box

- **FTP, and the reason is the other end.** Every desktop file manager opens
  `ftp://` already and a phone is one free app away, so nothing is installed on
  the sending side and nothing goes through anybody's server.
- **Port 2121, not 21.** Anything under 1024 needs root.
- **Passive only.** Active mode means the *server* dials back to the client,
  through whatever NAT and firewall sit between them on a home network.
- **`FtpPaths` is the whole security of it.** Every path a client sends goes
  through one place that resolves it against the share and refuses anything
  outside — `..`, an absolute path, or a symlink pointing out of the tree.
  Nothing else in the server builds a path itself, and the tests that matter
  most are the ones that try to escape.
- **The password changes on every start and the server is off by default.**
  While it is on, anybody on the network with the password can write to the
  box's storage; the screen says so instead of burying it.
- **`sink.addStream`, not `pipe`, for an upload.** A file sink takes
  `List<int>` and a socket hands out `Uint8List`; the two do not line up as
  consumer and stream, and it fails at compile time rather than at runtime.

## Reading the box's drives

- **Two different permissions.** Up to Android 10 it is runtime
  `READ_EXTERNAL_STORAGE`. From Android 11 that grants media only, and browsing
  a stick needs `MANAGE_EXTERNAL_STORAGE` — which has no dialog, only a
  settings screen the owner walks into, so the browser re-checks on every
  return rather than asking once.
- **A drive's root is derived, not guessed.** `getExternalFilesDirs` hands out
  `…/Android/data/<package>/files` per volume; everything before that is the
  volume. It is the only way to learn a removable drive's path without root,
  and it is what `StorageVolume.root` carries.
- **`root-path` in the FileProvider is deliberate.** A stick mounts at
  `/storage/XXXX-XXXX`, which neither `external-path` nor `cache-path` covers.
  The provider is not exported and grants one URI at a time, so this is not the
  hole it looks like.
- **Local files get their own player.** `LocalPlayerScreen`, not the film one:
  there is no `ContentDetails` behind a file on a stick, and the film player is
  built around one. Same reason `LivePlayerScreen` is separate.

## Testing

Tests drive the real client and real parsing with a fake transport; there is no
mocking library. Fixtures under `packages/*/test/fixtures/` are captured
responses, not hand-written.

Widget tests avoid anything that paints a poster: `CachedNetworkImage` wants a
writable cache directory the tester does not provide. Cover those screens
through their cubits instead.

## Android TV specifics

`Apps.kt` is the whole platform surface — installed apps, their artwork, how to
start them — read through `PackageManager` with launcher intents declared in
`<queries>`, never `QUERY_ALL_PACKAGES`. `BoxEvents.kt` registers its receivers
only while Dart is listening, because a launcher never stops running.

Making it the default home on a box that already has one:

```bash
adb shell cmd package set-home-activity tv.kinostrain.launcher/.MainActivity
```

Release signing: `apps/tv/android/kinostrain-release.jks`, credentials in
`key.properties`. Both are gitignored, and Gradle falls back to the debug key
when they are absent so a fresh clone still builds. Keep the keystore — updates
must be signed with the same key or Android refuses to install over.
