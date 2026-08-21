# movies-api

Monorepo for the kinostrain.com client stack: a transport-agnostic API client,
a stream resolver, and two Flutter apps built on top of them.

## Layout

```
apps/
  mobile/                Flutter app (iOS, Android) — BLoC/Cubit
  tv/                    Android TV launcher — the home screen *is* the movie app
packages/
  kinostrain_api/        typed client + models. No HTTP dependency.
  kinostrain_api_http/   KinostrainTransport backed by package:http
  ashdi_finder/          reads .m3u8 streams out of an ashdi.vip player page
  iptv/                  parses M3U playlists into channels
  fdroid/                reads the F-Droid catalogue: search and an app's builds
  sweet_tv/              sweet.tv's free channels: list, schedule, stream
  steam_discovery/       finds Steam machines on the LAN by their broadcast
  ftp_server/            a small FTP server for putting files on the box
  hls/                   reads an HLS master playlist into its qualities
  doh/                   resolves names over HTTPS
docs/
  API.md                 endpoint reference reverse-engineered from the capture
  SWEET_TV.md            sweet.tv's free-TV endpoints, from a second capture
  har/                   the original .har files the two were derived from
```

The split exists so the client stays agnostic of the HTTP library: the core
package defines `KinostrainTransport` and never performs I/O itself. Swapping
`http` for `dio` (or a fake in tests) means writing one small adapter, and no
consumer of the core package pulls in an HTTP stack it does not use.
`ashdi_finder` follows the same shape with its `AshdiFetcher`, `iptv` with its
`PlaylistFetcher`, `fdroid` with its `FdroidFetcher`, and `sweet_tv` with its
`SweetTvTransport`. `steam_discovery` goes further and touches no socket at
all: it turns datagrams into hosts and back, and the app opens the socket.

## Working in the workspace

[Dart pub workspaces](https://dart.dev/tools/pub/workspaces) (SDK >= 3.6), so
no melos — one resolution, one shared lockfile.

```bash
dart pub get                              # resolves every member at once
dart analyze                              # analyzes the whole workspace
dart format .

cd packages/kinostrain_api && dart test    # tests run per package
cd packages/kinostrain_api_http && dart test
cd packages/ashdi_finder && dart test
cd packages/iptv && dart test
cd packages/fdroid && dart test
cd packages/sweet_tv && dart test
cd packages/steam_discovery && dart test
cd packages/ftp_server && dart test
cd packages/hls && dart test
cd packages/doh && dart test
cd apps/mobile && flutter test
cd apps/tv && flutter test

cd packages/kinostrain_api && dart run example/main.dart   # hits the live API
cd apps/mobile && flutter run
cd apps/tv && flutter run -d <android-tv-device>
```

## The TV launcher

`apps/tv` replaces the box's home screen: its manifest claims `CATEGORY_HOME`,
so the remote's HOME button lands here and the box offers it as a launcher.
Dark blue-grey ground, one accent used as a ring and a glow rather than a fill.

- **Home** — split hero, then rails. "Продовжити дивитись" first whenever there
  is one, then the saved list, then trending and each section.
- **Catalog** — the site's own three-part browse menu: sections down the left,
  that section's genres in columns, years beside them. Picking one opens a
  poster grid that keeps loading as it is walked down.
- **Details** — tags, cast, and compact season and episode chips.
- **Player** — native HLS. The route is pushed before anything is resolved, so
  the crossfade starts on the same frame as the button press and the stream is
  found behind a blurred still of the title's own backdrop. Controls fade after
  four seconds; OK pauses, ←→ seek ten seconds, ↓ opens a panel that switches
  season, episode and voice-over without leaving the picture.
- **Search** — a D-pad keyboard against the real `/search` endpoint, debounced
  so a burst of keystrokes costs one request.
- **Apps** — everything else installed on the box, by banner or icon.
- **Settings** — accent, ground, interface scale, idle timeout, focus glow, and
  a way through to the box's own settings. Everything applies on the press.
- **Ambient** — after the idle timeout the interface gets out of the way and
  leaves a drifting clock.

### How playback works

The catalogue hands out embed pages, not streams. `ashdi_finder` reads the
Playerjs config out of one and returns the `.m3u8` behind it; `StreamResolver`
walks a season's voice-overs until one yields a stream, and `video_player`
(i.e. ExoPlayer) plays it. That is what makes the custom controls, the
crossfade and mid-playback switching possible — a WebView could not do any of
them.

Two things follow, both deliberate: playback skips the provider's ad layer, and
extraction breaks if ashdi changes its player page. Only ashdi's embed is
understood; another provider's link is skipped rather than guessed at.

### Android side

`Apps.kt` is the whole platform surface — what is installed, its artwork, and
how to start it — read through `PackageManager` with the two launcher intents
declared in `<queries>` rather than by asking for `QUERY_ALL_PACKAGES`.
`BoxEvents.kt` streams package and network changes and registers its receivers
only while Dart is listening, because a launcher is the one app that never
stops running.

Making it the default home on a device that already has one:

```bash
adb shell cmd package set-home-activity tv.kinostrain.launcher/.MainActivity
```

### Release builds

```bash
cd apps/tv && flutter build apk --release
```

Signed from `android/key.properties` and `android/kinostrain-release.jks`, both
gitignored; Gradle falls back to the debug key when they are absent, so a fresh
clone still builds. Keep the keystore — an update signed with a different key
will not install over an existing one.

## The phone app

`apps/mobile` — three screens, dark Material 3, Ukrainian UI.

- **Home** — hero slider over `/slider`, a trending rail, and section chips
  that re-scope both.
- **Catalog** — section tabs, genre and year pickers built from
  `/catalog/filters` (nothing hardcoded, so a new genre appears without a
  release), infinite scroll over `/catalog`.
- **Details** — backdrop, facts, cast, seasons, franchise, and a sheet listing
  every stream the title actually has. Providers a season advertises but does
  not carry are filtered out.

State is BLoC/Cubit in both apps. Cubits hold a single state class with a
`LoadStatus` field rather than one class per phase, because a catalog has to
keep showing its items while the next page loads. The catalog cubits carry a
request token so a slow response for a filter the user has moved away from is
dropped instead of overwriting fresher results.

The transport is chosen once, at the edge of each app:

```dart
KinostrainApi(transport: HttpTransport())
```

Nothing else knows an HTTP library exists, which is also what makes the tests
cheap: they swap in a fake transport and run the real client, real parsing,
real cubits.

### Adding a platform

```bash
cd apps/mobile && flutter create --platforms=macos .
```

> On Flutter **web** the API's CORS policy (`access-control-allow-origin:
> https://kinostrain.com`) blocks browser requests from any other origin.
> Native targets are unaffected; a web build needs its own proxy.

### Adding another workspace member

Give it `resolution: workspace` and list it under `workspace:` in the root
pubspec. Members resolve to their local path automatically — no `path:`
dependencies and no version bumping while developing.

## Where the API description comes from

Everything is derived from captured traffic, not from official documentation —
see `docs/API.md`. Field types and nullability reflect what actually appeared
in that traffic; anything unverified is marked as such in the dartdoc rather
than guessed at.

Two behaviours are worth knowing before reading the models, because neither is
visible from a single response:

- **Seasons are lazy.** `/content/{slug}` lists every season a series has but
  fills in exactly one; the rest arrive from `/content/{slug}?season=N`. An
  empty season means *not fetched*, not *nothing to watch* — `Season.isLoaded`
  tells them apart.
- **Serials key their players by episode number**, films by provider. Both go
  through `Season.sourcesFor(provider, episode:)`.

`CLAUDE.md` carries the rest of the working notes.
