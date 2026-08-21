# Landing

One static page: what the launcher is, what it looks like, and the APK.

Hugo rather than a JS framework — the page has no interactivity worth a
runtime, and Hugo extended compiles the SCSS itself, so there is no
`node_modules` and no build step beyond one binary.

```bash
hugo server            # localhost:1313, live reload
hugo --gc --minify     # builds into public/
```

## The download

`static/downloads/` is where the APK goes, and it is gitignored — a 49 MB
release artifact does not belong in the repo. Drop it in before deploying:

```bash
cp ../../apps/tv/build/app/outputs/flutter-apk/app-release.apk \
   static/downloads/kinostrain-launcher.apk
```

`data/release.json` carries the version, size and checksum the page prints.
Regenerate it whenever the APK changes, so the page never advertises a
checksum that does not match the file beside it:

```bash
APK=../../apps/tv/build/app/outputs/flutter-apk/app-release.apk
shasum -a 256 "$APK"
stat -f '%z' "$APK"
```

## Styling

`assets/scss/_tokens.scss` is the launcher's own Nocturne palette, so the page
and the thing it hands out look like one product. Keep the two in step.

Note the syntax: Hugo extended ships **libsass**, which understands `@import`
but not `@use`. Reaching for `@use` means installing dart-sass separately.

## Screenshots

`static/shots/` holds captures from a real box. Two of the four screens the
page could show are not in there yet — the catalogue menu and settings — so
the page only claims the two it has.

They contain film posters and artwork belonging to their rights holders. That
is ordinary for an app listing, but it is worth a deliberate decision rather
than an accident before this goes public.
