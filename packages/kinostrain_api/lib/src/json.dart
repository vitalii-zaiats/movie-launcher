import 'exceptions.dart';

/// A decoded JSON object.
typedef JsonMap = Map<String, dynamic>;

/// Tolerant read helpers used by every `fromJson` in this package.
///
/// Nullable getters return `null` for a missing field, a JSON `null` or a
/// value of an unexpected type — the client stays usable when the upstream
/// API grows or loosens a field. Non-nullable getters throw
/// [KinostrainSerializationException] naming the field, because a missing
/// required field means the model can no longer be trusted.
extension JsonMapReader on JsonMap {
  Never _fail(String key, String expected, {String? owner}) {
    final where = owner == null ? key : '$owner.$key';
    throw KinostrainSerializationException(
      'expected $expected at `$where`, got ${this[key].runtimeType}',
    );
  }

  String requireString(String key, {String? owner}) {
    final value = this[key];
    if (value is String) return value;
    _fail(key, 'String', owner: owner);
  }

  String? stringOrNull(String key) {
    final value = this[key];
    return value is String ? value : null;
  }

  int requireInt(String key, {String? owner}) {
    final value = this[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    _fail(key, 'int', owner: owner);
  }

  int? intOrNull(String key) {
    final value = this[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  /// Reads a number that the API sends as either `int` or `double`
  /// (`imdbMark` is `7` for some titles and `6.4` for others).
  double? doubleOrNull(String key) {
    final value = this[key];
    return value is num ? value.toDouble() : null;
  }

  bool boolOr(String key, {bool fallback = false}) {
    final value = this[key];
    return value is bool ? value : fallback;
  }

  /// Parses an ISO-8601 timestamp such as `2026-08-18T00:00:00+03:00`.
  DateTime? dateTimeOrNull(String key) {
    final value = this[key];
    return value is String ? DateTime.tryParse(value) : null;
  }

  JsonMap? mapOrNull(String key) {
    final value = this[key];
    return value is Map ? value.cast<String, dynamic>() : null;
  }

  /// Maps a JSON array of objects, silently skipping entries that are not
  /// objects. Returns an empty list when the field is absent or not a list.
  List<T> listOf<T>(String key, T Function(JsonMap json) parse) {
    final value = this[key];
    if (value is! List) return const [];
    return <T>[
      for (final item in value)
        if (item is Map) parse(item.cast<String, dynamic>()),
    ];
  }

  /// Same as [listOf] but returns `null` (rather than an empty list) when the
  /// field is absent or `null`, so "no data" stays distinguishable from
  /// "empty collection".
  List<T>? listOrNullOf<T>(String key, T Function(JsonMap json) parse) =>
      this[key] is List ? listOf(key, parse) : null;

  List<String> stringList(String key) {
    final value = this[key];
    if (value is! List) return const [];
    return <String>[
      for (final item in value)
        if (item is String) item,
    ];
  }

  List<String>? stringListOrNull(String key) =>
      this[key] is List ? stringList(key) : null;
}
