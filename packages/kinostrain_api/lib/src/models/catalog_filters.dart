import '../equality.dart';
import '../json.dart';
import 'content_type.dart';
import 'genre.dart';
import 'year_option.dart';

/// The genre and year options available for one [ContentType].
class ContentTypeFilters {
  const ContentTypeFilters({
    required this.popularGenres,
    required this.otherGenres,
    required this.years,
    required this.totalCount,
  });

  factory ContentTypeFilters.fromJson(JsonMap json) {
    final genres = json.mapOrNull('genres') ?? const <String, dynamic>{};
    return ContentTypeFilters(
      popularGenres: genres.listOf('popular', Genre.fromJson),
      otherGenres: genres.listOf('other', Genre.fromJson),
      years: json.listOf('years', YearOption.fromJson),
      totalCount: json.intOrNull('totalCount') ?? 0,
    );
  }

  /// Genres the site surfaces up front.
  final List<Genre> popularGenres;

  /// The long tail, shown behind a "more" toggle on the website.
  final List<Genre> otherGenres;

  final List<YearOption> years;

  /// How many titles this section holds in total.
  final int totalCount;

  /// Popular genres first, then the rest.
  List<Genre> get allGenres => [...popularGenres, ...otherGenres];

  /// Looks up a genre by its slug across both groups.
  Genre? genreBySlug(String slug) {
    for (final genre in allGenres) {
      if (genre.slug == slug) return genre;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is ContentTypeFilters &&
      listEquals(other.popularGenres, popularGenres) &&
      listEquals(other.otherGenres, otherGenres) &&
      listEquals(other.years, years) &&
      other.totalCount == totalCount;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(popularGenres),
    Object.hashAll(otherGenres),
    Object.hashAll(years),
    totalCount,
  );

  @override
  String toString() =>
      'ContentTypeFilters(${allGenres.length} genres, $totalCount titles)';
}

/// The whole `/catalog/filters` response: one [ContentTypeFilters] per section.
class CatalogFilters {
  const CatalogFilters({required this.byType, this.unknownTypeKeys = const []});

  factory CatalogFilters.fromJson(JsonMap json) {
    final byType = <ContentType, ContentTypeFilters>{};
    final unknown = <String>[];
    for (final entry in json.entries) {
      final type = ContentType.tryParse(entry.key);
      final value = entry.value;
      if (value is! Map) continue;
      if (type == null) {
        unknown.add(entry.key);
        continue;
      }
      byType[type] = ContentTypeFilters.fromJson(value.cast<String, dynamic>());
    }
    return CatalogFilters(byType: byType, unknownTypeKeys: unknown);
  }

  final Map<ContentType, ContentTypeFilters> byType;

  /// Section keys the server sent that this package does not model yet.
  /// Empty in normal operation; non-empty means the API grew a new section.
  final List<String> unknownTypeKeys;

  /// Filters for [type], or `null` if the response omitted that section.
  ContentTypeFilters? operator [](ContentType type) => byType[type];

  /// Titles across all sections.
  int get totalCount =>
      byType.values.fold(0, (sum, filters) => sum + filters.totalCount);

  @override
  bool operator ==(Object other) =>
      other is CatalogFilters &&
      mapEquals(other.byType, byType) &&
      listEquals(other.unknownTypeKeys, unknownTypeKeys);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(byType.keys),
    Object.hashAll(byType.values),
    totalCount,
  );

  @override
  String toString() => 'CatalogFilters(${byType.keys.join(', ')})';
}
