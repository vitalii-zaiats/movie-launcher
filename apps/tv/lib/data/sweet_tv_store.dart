import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// What the box remembers about sweet.tv: who it says it is, and whether the
/// owner wants those channels at all.
///
/// The identity is a UUID this box invents once. It stands in for an account —
/// there is none — and it has to survive restarts: a new one every launch would
/// look to the service like a new device every launch.
class SweetTvStore {
  SweetTvStore(this._prefs);

  static const _uuidKey = 'sweet.uuid';
  static const _enabledKey = 'sweet.enabled';

  static Future<SweetTvStore> open() async =>
      SweetTvStore(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  /// This box's identity, made on first use and kept after.
  String get uuid {
    final stored = _prefs.getString(_uuidKey);
    if (stored != null && stored.isNotEmpty) return stored;

    final fresh = _uuid();
    _prefs.setString(_uuidKey, fresh);
    return fresh;
  }

  /// Whether to load sweet.tv's channels alongside the playlists. On by
  /// default: it is a free list that needs no setting up, and a source nobody
  /// knows to switch on is a source nobody uses.
  bool get enabled => _prefs.getBool(_enabledKey) ?? true;

  Future<void> setEnabled(bool value) => _prefs.setBool(_enabledKey, value);

  Future<void> clear() async {
    await _prefs.remove(_uuidKey);
    await _prefs.remove(_enabledKey);
  }

  /// A version-4 UUID, spelled the way the service's own clients spell theirs.
  ///
  /// Hand-rolled rather than pulled in as a dependency: this is the only place
  /// in the app that needs one, and it needs it to be unique on this box, not
  /// unguessable.
  static String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
