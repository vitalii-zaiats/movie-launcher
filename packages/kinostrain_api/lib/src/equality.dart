/// Minimal deep-equality helpers, so models can offer value equality without
/// pulling in `collection` or `equatable`.
bool listEquals<T>(List<T>? a, List<T>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool mapEquals<K, V>(Map<K, V>? a, Map<K, V>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key)) return false;
    final other = b[entry.key];
    if (entry.value is List && other is List) {
      if (!listEquals<Object?>(entry.value as List<Object?>, other)) {
        return false;
      }
    } else if (entry.value != other) {
      return false;
    }
  }
  return true;
}
