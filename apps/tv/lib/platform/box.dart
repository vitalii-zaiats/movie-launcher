import 'dart:async';
import 'package:flutter/services.dart';

/// One app installed on the box.
class InstalledApp {
  const InstalledApp({
    required this.package,
    required this.label,
    required this.leanback,
  });

  final String package;
  final String label;

  /// Whether the app files its entry under `LEANBACK_LAUNCHER` — i.e. it was
  /// written for a television rather than a phone.
  final bool leanback;

  @override
  bool operator ==(Object other) =>
      other is InstalledApp &&
      other.package == package &&
      other.label == label &&
      other.leanback == leanback;

  @override
  int get hashCode => Object.hash(package, label, leanback);
}

/// An app's artwork, already decoded to PNG bytes on the Android side.
class AppArt {
  const AppArt({required this.bytes, required this.banner});

  final Uint8List bytes;

  /// `true` for a 16:9 banner, `false` for a square-ish icon. The two want
  /// laying out differently.
  final bool banner;
}

/// One writable volume on the box.
class StorageVolume {
  const StorageVolume({
    required this.label,
    required this.path,
    required this.root,
    required this.removable,
    required this.totalBytes,
    required this.freeBytes,
  });

  /// What the system calls it — `Внутрішня пам'ять`, an SD card's own name.
  final String label;

  final String path;

  /// The drive's own root, where browsing it starts. [path] is this app's
  /// directory on the drive, which is not somewhere anybody wants to land.
  final String root;

  /// A card or a stick, as opposed to the box's built-in storage.
  final bool removable;

  final int totalBytes;
  final int freeBytes;

  int get usedBytes => totalBytes - freeBytes;

  /// 0–1. Zero when the volume did not report a size.
  double get usedFraction =>
      totalBytes <= 0 ? 0 : (usedBytes / totalBytes).clamp(0.0, 1.0);

  /// Worth flagging: below this a download has nowhere to land.
  bool get isNearlyFull => totalBytes > 0 && usedFraction >= 0.92;

  @override
  bool operator ==(Object other) =>
      other is StorageVolume &&
      other.path == path &&
      other.totalBytes == totalBytes &&
      other.freeBytes == freeBytes;

  @override
  int get hashCode => Object.hash(path, totalBytes, freeBytes);
}

/// One entry in a directory on the box.
class BoxFile {
  const BoxFile({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.bytes,
    required this.modified,
  });

  final String name;
  final String path;
  final bool isDirectory;

  /// Meaningless for a directory, which is why the screen does not show it.
  final int bytes;

  final DateTime modified;

  /// Lower-case, without the dot. Empty when the name carries none.
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  static const _video = {
    'mkv',
    'mp4',
    'avi',
    'mov',
    'm4v',
    'webm',
    'ts',
    'm2ts',
    'mpg',
    'mpeg',
    'wmv',
    'flv',
    '3gp',
  };
  static const _audio = {'mp3', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'wav'};

  /// Whether the launcher's own player can take it, rather than handing it to
  /// whatever else the box has — which on a bare box is nothing.
  bool get isPlayable =>
      _video.contains(extension) || _audio.contains(extension);

  bool get isVideo => _video.contains(extension);

  bool get isApk => extension == 'apk';
}

/// A drive, at its own root, for browsing.
class BoxRoot {
  const BoxRoot({
    required this.label,
    required this.path,
    required this.removable,
  });

  final String label;
  final String path;
  final bool removable;
}

/// One mode the panel accepts.
class DisplayMode {
  const DisplayMode({
    required this.id,
    required this.width,
    required this.height,
    required this.refreshRate,
    required this.active,
  });

  /// What [Box.preferMode] takes. Assigned by Android, not by us.
  final int id;

  final int width;
  final int height;
  final double refreshRate;

  /// Whether this is the one running now.
  final bool active;

  String get label =>
      '$width × $height · ${refreshRate.toStringAsFixed(refreshRate % 1 == 0 ? 0 : 2)} Гц';
}

/// What the panel is running at, and what the app is drawing into.
///
/// Two different numbers on purpose. A box can render at 1080p and hand that to
/// a 4K panel to upscale — from inside the app the two look identical, and the
/// only symptom is that everything is slightly soft.
class DisplayInfo {
  const DisplayInfo({
    required this.modeWidth,
    required this.modeHeight,
    required this.refreshRate,
    required this.surfaceWidth,
    required this.surfaceHeight,
    required this.densityDpi,
    required this.density,
    required this.modes,
    required this.preferredModeId,
  });

  /// The HDMI link: what the box sends to the panel.
  final int modeWidth;
  final int modeHeight;
  final double refreshRate;

  /// The surface Android gives the app, in real pixels.
  final int surfaceWidth;
  final int surfaceHeight;

  final int densityDpi;
  final double density;

  final List<DisplayMode> modes;

  /// What this window asked for, which is not always what it got — the system
  /// may refuse, and then this and the running mode disagree.
  final int preferredModeId;

  /// Whether something between the app and the panel is scaling the picture.
  ///
  /// This is the whole reason the screen exists: a launcher drawing 1080p onto
  /// a 4K panel looks blurred and has nothing on screen to say why.
  bool get isUpscaled =>
      surfaceWidth > 0 && modeWidth > 0 && surfaceWidth < modeWidth;

  /// A mode bigger than the one running, which the panel would accept.
  DisplayMode? get bestUnused {
    DisplayMode? best;
    for (final mode in modes) {
      if (mode.active || mode.width <= modeWidth) continue;
      if (best == null || mode.width > best.width) best = mode;
    }
    return best;
  }
}

/// Something the box said without being asked.
sealed class BoxEvent {
  const BoxEvent();
}

/// HOME was pressed while this launcher already was on screen.
class HomePressed extends BoxEvent {
  const HomePressed();
}

/// The set of installed apps changed.
class PackagesChanged extends BoxEvent {
  const PackagesChanged();
}

/// What the box is connected by: `ethernet`, `wifi`, `cellular` or `none`.
class LinkChanged extends BoxEvent {
  const LinkChanged(this.link);

  final String link;

  bool get isOffline => link == 'none';
}

/// The Android half of the launcher, as seen from Dart.
class Box {
  const Box();

  static const _calls = MethodChannel('tv.kinostrain/launcher');
  static const _events = EventChannel('tv.kinostrain/launcher/events');

  /// Everything with a way in, by label, this launcher excepted.
  Future<List<InstalledApp>> apps() async {
    final raw = await _calls.invokeListMethod<Object?>('apps') ?? const [];
    return [
      for (final entry in raw)
        if (entry is Map)
          InstalledApp(
            package: entry['package']! as String,
            label: entry['label']! as String,
            leanback: entry['leanback'] as bool? ?? false,
          ),
    ];
  }

  /// One app's banner or icon. `null` when it has neither.
  Future<AppArt?> art(String package) async {
    final raw = await _calls.invokeMapMethod<String, Object?>('art', package);
    final bytes = raw?['bytes'];
    if (bytes is! Uint8List) return null;
    return AppArt(bytes: bytes, banner: raw?['banner'] as bool? ?? false);
  }

  /// Starts an app. `false` when there was nothing to start.
  Future<bool> launch(String package) async =>
      await _calls.invokeMethod<bool>('launch', package) ?? false;

  /// Opens the box's own settings — inputs, network, storage.
  Future<bool> settings() async =>
      await _calls.invokeMethod<bool>('settings') ?? false;

  /// The volumes this box can write to, with how full each one is.
  Future<List<StorageVolume>> storage() async {
    final raw = await _calls.invokeListMethod<Object?>('storage') ?? const [];
    return [
      for (final entry in raw)
        if (entry is Map)
          StorageVolume(
            label: entry['label']! as String,
            path: entry['path']! as String,
            root: entry['root'] as String? ?? entry['path']! as String,
            removable: entry['removable'] as bool? ?? false,
            totalBytes: entry['total'] as int? ?? 0,
            freeBytes: entry['free'] as int? ?? 0,
          ),
    ];
  }

  /// Opens the system's Wi-Fi picker.
  ///
  /// Not a list this app draws: since Android 10 a third-party app cannot join
  /// the *system* to a network, so a self-drawn list would be one nothing on
  /// it works from. On Android 10 and up this slides a panel over the app; on
  /// a box without one it falls back to the Wi-Fi settings screen.
  Future<bool> wifi() async => await _calls.invokeMethod<bool>('wifi') ?? false;

  /// The processor architectures this box runs, best first.
  ///
  /// F-Droid builds an APK per architecture, so this is what decides which
  /// download is the right one. An empty list means the box did not say, and
  /// the caller should not guess.
  Future<List<String>> abis() async =>
      await _calls.invokeListMethod<String>('abis') ?? const [];

  /// The directory a download may land in — inside the app's own cache.
  Future<String> stagingDir() async =>
      await _calls.invokeMethod<String>('stagingDir') ?? '';

  /// Whether the owner has allowed this launcher to offer apps for install.
  Future<bool> canInstall() async =>
      await _calls.invokeMethod<bool>('canInstall') ?? false;

  /// Opens the settings screen that grants it.
  Future<bool> requestInstall() async =>
      await _calls.invokeMethod<bool>('requestInstall') ?? false;

  /// Hands a downloaded APK to the system installer, which asks the owner.
  ///
  /// Not a silent install — that needs Device Owner, and a factory-fresh box
  /// to set it on. The confirmation is the point.
  Future<bool> install(String path) async =>
      await _calls.invokeMethod<bool>('install', path) ?? false;

  /// Throws away everything staged for install.
  Future<void> clearStaging() => _calls.invokeMethod<bool>('clearStaging');

  /// Whether this app may read the drives.
  ///
  /// From Android 11 this is *All files access*, which has no dialog — only a
  /// settings screen. [requestReadFiles] opens it.
  Future<bool> canReadFiles() async =>
      await _calls.invokeMethod<bool>('canReadFiles') ?? false;

  Future<bool> requestReadFiles() async =>
      await _calls.invokeMethod<bool>('requestReadFiles') ?? false;

  /// The drives, each at its own root — where browsing starts.
  Future<List<BoxRoot>> roots() async {
    final raw = await _calls.invokeListMethod<Object?>('roots') ?? const [];
    return [
      for (final entry in raw)
        if (entry is Map)
          BoxRoot(
            label: entry['label']! as String,
            path: entry['path']! as String,
            removable: entry['removable'] as bool? ?? false,
          ),
    ];
  }

  /// One directory, folders first and then by name — sorted on the Android
  /// side, where the names actually live.
  Future<List<BoxFile>> listDir(String path) async {
    final raw =
        await _calls.invokeListMethod<Object?>('listDir', path) ?? const [];
    return [
      for (final entry in raw)
        if (entry is Map)
          BoxFile(
            name: entry['name']! as String,
            path: entry['path']! as String,
            isDirectory: entry['dir'] as bool? ?? false,
            bytes: entry['size'] as int? ?? 0,
            modified: DateTime.fromMillisecondsSinceEpoch(
              entry['modified'] as int? ?? 0,
            ),
          ),
    ];
  }

  /// Hands a file to whatever on the box claims to open its kind.
  Future<bool> openFile(String path) async =>
      await _calls.invokeMethod<bool>('openFile', path) ?? false;

  /// What the panel is running at. `null` when the box did not say.
  Future<DisplayInfo?> display() async {
    final raw = await _calls.invokeMapMethod<String, Object?>('screen');
    if (raw == null || raw.isEmpty) return null;

    return DisplayInfo(
      modeWidth: raw['modeWidth'] as int? ?? 0,
      modeHeight: raw['modeHeight'] as int? ?? 0,
      refreshRate: (raw['refreshRate'] as num?)?.toDouble() ?? 0,
      surfaceWidth: raw['surfaceWidth'] as int? ?? 0,
      surfaceHeight: raw['surfaceHeight'] as int? ?? 0,
      densityDpi: raw['densityDpi'] as int? ?? 0,
      density: (raw['density'] as num?)?.toDouble() ?? 0,
      preferredModeId: raw['preferredModeId'] as int? ?? 0,
      modes: [
        for (final entry in raw['modes'] as List? ?? const [])
          if (entry is Map)
            DisplayMode(
              id: entry['id'] as int? ?? 0,
              width: entry['width'] as int? ?? 0,
              height: entry['height'] as int? ?? 0,
              refreshRate: (entry['refreshRate'] as num?)?.toDouble() ?? 0,
              active: entry['active'] as bool? ?? false,
            ),
      ],
    );
  }

  /// Asks the system for a display mode. `0` hands the choice back.
  ///
  /// A request, not a command — the documented, permission-free way to change
  /// what the box outputs, and the system is free to refuse it.
  Future<bool> preferMode(int modeId) async =>
      await _calls.invokeMethod<bool>('preferMode', modeId) ?? false;

  /// Opens an app's page in the box's store.
  ///
  /// For apps this launcher cannot fetch itself — Steam Link is on Play and
  /// nowhere else, so the F-Droid path is no help there.
  Future<bool> store(String package) async =>
      await _calls.invokeMethod<bool>('store', package) ?? false;

  /// Opens a page full screen, in a window of its own.
  ///
  /// Not a WebView inside the Flutter tree: embedded as a platform view, the
  /// arrow keys never reach the page — Flutter's focus traversal takes them
  /// first and walks the widget tree instead. Its own activity gets the key
  /// events the way a browser does, so the page's own navigation works and a
  /// gamepad reaches it.
  ///
  /// [agent] is what the page is told it is talking to. The sites worth opening
  /// this way refuse anything that looks like a television.
  Future<bool> openWeb(String url, {String? agent}) async =>
      await _calls.invokeMethod<bool>('openWeb', {
        'url': url,
        'agent': agent,
      }) ??
      false;

  /// Holds the lock that lets broadcast datagrams reach this app.
  ///
  /// Only for the length of a scan. Without it discovery is silent on Wi-Fi and
  /// works over Ethernet — a difference that reads as a protocol bug.
  Future<bool> holdMulticast() async =>
      await _calls.invokeMethod<bool>('holdMulticast') ?? false;

  Future<bool> releaseMulticast() async =>
      await _calls.invokeMethod<bool>('releaseMulticast') ?? false;

  /// HOME presses, package changes and network changes, as one stream.
  Stream<BoxEvent> events() => _events
      .receiveBroadcastStream()
      .map<BoxEvent?>((raw) {
        if (raw is! Map) return null;
        return switch (raw['kind']) {
          'home' => const HomePressed(),
          'packages' => const PackagesChanged(),
          'link' => LinkChanged(raw['link'] as String? ?? 'none'),
          _ => null,
        };
      })
      .where((event) => event != null)
      .cast<BoxEvent>();
}
