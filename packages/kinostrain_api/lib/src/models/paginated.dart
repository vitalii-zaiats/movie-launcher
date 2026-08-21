import '../equality.dart';
import '../exceptions.dart';
import '../json.dart';
import 'page_meta.dart';

/// A `{ "data": [...], "meta": {...} }` response.
class Paginated<T> {
  const Paginated({required this.items, required this.meta});

  factory Paginated.fromJson(JsonMap json, T Function(JsonMap json) parseItem) {
    final meta = json.mapOrNull('meta');
    if (meta == null) {
      throw KinostrainSerializationException(
        'expected a `meta` object on a paginated response',
      );
    }
    return Paginated<T>(
      items: json.listOf('data', parseItem),
      meta: PageMeta.fromJson(meta),
    );
  }

  final List<T> items;
  final PageMeta meta;

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
  int get length => items.length;

  /// Convenience passthrough for `meta.hasNextPage`.
  bool get hasNextPage => meta.hasNextPage;

  /// Returns a new page object with [items] mapped through [transform],
  /// keeping the same [meta].
  Paginated<R> map<R>(R Function(T item) transform) => Paginated<R>(
    items: items.map(transform).toList(growable: false),
    meta: meta,
  );

  @override
  bool operator ==(Object other) =>
      other is Paginated<T> &&
      listEquals(other.items, items) &&
      other.meta == meta;

  @override
  int get hashCode => Object.hash(Object.hashAll(items), meta);

  @override
  String toString() => 'Paginated<$T>(${items.length} items, $meta)';
}
