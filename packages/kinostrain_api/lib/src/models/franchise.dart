import '../equality.dart';
import '../json.dart';

/// One entry in a franchise's ordered list of titles.
class FranchiseItem {
  const FranchiseItem({
    required this.name,
    required this.originalName,
    required this.slug,
    required this.format,
    required this.isCurrent,
    this.year,
    this.imdbMark,
    this.posterUrl,
    this.seasonNumber,
    this.lastUrlSuffix,
  });

  factory FranchiseItem.fromJson(JsonMap json) {
    const owner = 'FranchiseItem';
    return FranchiseItem(
      name: json.requireString('name', owner: owner),
      originalName: json.requireString('originalName', owner: owner),
      slug: json.requireString('slug', owner: owner),
      format: json.stringOrNull('format') ?? '',
      isCurrent: json.boolOr('isCurrent'),
      year: json.intOrNull('year'),
      imdbMark: json.doubleOrNull('imdbMark'),
      posterUrl: json.stringOrNull('posterUrl'),
      seasonNumber: json.intOrNull('seasonNumber'),
      lastUrlSuffix: json.stringOrNull('lastUrlSuffix'),
    );
  }

  final String name;
  final String originalName;
  final String slug;
  final String format;

  /// `true` for the title whose detail page you are looking at.
  final bool isCurrent;

  final int? year;
  final double? imdbMark;
  final String? posterUrl;

  /// Set when the entry is a specific season rather than a whole title.
  final int? seasonNumber;
  final String? lastUrlSuffix;

  @override
  bool operator ==(Object other) =>
      other is FranchiseItem &&
      other.slug == slug &&
      other.name == name &&
      other.originalName == originalName &&
      other.format == format &&
      other.isCurrent == isCurrent &&
      other.year == year &&
      other.imdbMark == imdbMark &&
      other.posterUrl == posterUrl &&
      other.seasonNumber == seasonNumber &&
      other.lastUrlSuffix == lastUrlSuffix;

  @override
  int get hashCode => Object.hashAll([
    slug,
    name,
    originalName,
    format,
    isCurrent,
    year,
    imdbMark,
    posterUrl,
    seasonNumber,
    lastUrlSuffix,
  ]);

  @override
  String toString() => 'FranchiseItem($slug${isCurrent ? ', current' : ''})';
}

/// A collection a title belongs to, with its sibling titles.
class Franchise {
  const Franchise({
    required this.name,
    required this.slug,
    required this.items,
    this.description,
  });

  factory Franchise.fromJson(JsonMap json) {
    const owner = 'Franchise';
    return Franchise(
      name: json.requireString('name', owner: owner),
      slug: json.requireString('slug', owner: owner),
      items: json.listOf('items', FranchiseItem.fromJson),
      description: json.stringOrNull('description'),
    );
  }

  final String name;
  final String slug;
  final List<FranchiseItem> items;
  final String? description;

  /// The entry marked `isCurrent`, if the API flagged one.
  FranchiseItem? get current =>
      items.where((item) => item.isCurrent).firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is Franchise &&
      other.slug == slug &&
      other.name == name &&
      other.description == description &&
      listEquals(other.items, items);

  @override
  int get hashCode =>
      Object.hash(slug, name, description, Object.hashAll(items));

  @override
  String toString() => 'Franchise($slug, ${items.length} items)';
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
