import '../equality.dart';
import '../json.dart';
import 'content_type.dart';
import 'genre.dart';
import 'ready_season.dart';

/// A content item in list form.
///
/// One class covers `/catalog`, `/trending`, `/slider` and
/// `POST /content/cards`, because they return the same object with different
/// amounts of detail. Fields that only some endpoints populate are nullable —
/// see the doc comment on each one for where it comes from.
class ContentCard {
  const ContentCard({
    required this.name,
    required this.originalName,
    required this.slug,
    required this.typeRaw,
    required this.format,
    required this.posterUrl,
    required this.genres,
    required this.seasonsCount,
    this.type,
    this.imdbMark,
    this.yearStart,
    this.yearEnd,
    this.lastUpdatePage,
    this.firstReadySeason,
    this.lastReadySeason,
    this.sliderPosterUrl,
    this.sliderUrl,
    this.shortDescription,
    this.time,
    this.country,
    this.ageRestrictions,
    this.trailerYoutubeId,
    this.averageRating,
    this.ratingsCount,
  });

  factory ContentCard.fromJson(JsonMap json) {
    const owner = 'ContentCard';
    final firstReady = json.mapOrNull('firstReadySeason');
    final lastReady = json.mapOrNull('lastReadySeason');
    return ContentCard(
      name: json.requireString('name', owner: owner),
      originalName: json.requireString('originalName', owner: owner),
      slug: json.requireString('slug', owner: owner),
      typeRaw: json.requireString('type', owner: owner),
      type: ContentType.tryParse(json.stringOrNull('type')),
      format: json.requireString('format', owner: owner),
      posterUrl: json.requireString('posterUrl', owner: owner),
      genres: json.listOf('genres', Genre.fromJson),
      seasonsCount: json.intOrNull('seasonsCount') ?? 0,
      imdbMark: json.doubleOrNull('imdbMark'),
      yearStart: json.intOrNull('yearStart'),
      yearEnd: json.intOrNull('yearEnd'),
      lastUpdatePage: json.dateTimeOrNull('lastUpdatePage'),
      firstReadySeason: firstReady == null
          ? null
          : ReadySeason.fromJson(firstReady),
      lastReadySeason: lastReady == null
          ? null
          : ReadySeason.fromJson(lastReady),
      sliderPosterUrl: json.stringOrNull('sliderPosterUrl'),
      sliderUrl: json.stringOrNull('sliderUrl'),
      shortDescription: json.stringOrNull('shortDescription'),
      time: json.stringOrNull('time'),
      country: json.stringOrNull('country'),
      ageRestrictions: json.intOrNull('ageRestrictions'),
      trailerYoutubeId: json.stringOrNull('trailerYoutubeId'),
      averageRating: json.intOrNull('averageRating'),
      ratingsCount: json.intOrNull('ratingsCount'),
    );
  }

  /// Localised title.
  final String name;

  /// Title in the original language.
  final String originalName;

  /// Stable identifier used by `/content/{slug}` and by the website URL.
  final String slug;

  /// Parsed section, or `null` if the server sent a value this package does
  /// not know yet — [typeRaw] always holds the original string.
  final ContentType? type;

  /// The `type` field exactly as sent by the server.
  final String typeRaw;

  /// Presentation form, `film` or `serial`. Note this is independent of
  /// [type]: an `anime` can be either.
  final String format;

  final String posterUrl;
  final List<Genre> genres;

  /// Number of seasons; `1` for films.
  final int seasonsCount;

  /// IMDb score. The API sends it as `7` or `6.4`, both land here as a double.
  /// `null` when the title has no IMDb rating.
  final double? imdbMark;

  final int? yearStart;

  /// End year for finished multi-year series; `null` for films and ongoing
  /// series.
  final int? yearEnd;

  /// When the content page was last touched upstream. Useful for "recently
  /// updated" ordering. Absent on `/slider`.
  final DateTime? lastUpdatePage;

  final ReadySeason? firstReadySeason;
  final ReadySeason? lastReadySeason;

  /// Wide artwork. Only `/trending` and `/slider` populate these two.
  final String? sliderPosterUrl;
  final String? sliderUrl;

  /// Synopsis. Populated by `/trending` and `/slider`.
  final String? shortDescription;

  /// Human-readable runtime, e.g. `1 год 50 хв`. Not a machine-readable
  /// duration — the API sends a localised string.
  final String? time;

  /// Production country, as a display string. `/trending` and `/slider` only.
  final String? country;

  /// Minimum age, e.g. `18`. `/slider` only.
  final int? ageRestrictions;

  /// YouTube video id of the trailer. `/slider` only.
  final String? trailerYoutubeId;

  /// Site rating and its vote count. `POST /content/cards` only.
  final int? averageRating;
  final int? ratingsCount;

  /// Whether this card describes something with episodes.
  bool get isSeries => format == 'serial';

  /// `2019` for a film, `2019 – 2023` for a finished series, `2019 – …` when
  /// still running. `null` when the API sent no start year.
  String? get yearLabel {
    if (yearStart == null) return null;
    if (!isSeries) return '$yearStart';
    return yearEnd == null ? '$yearStart – …' : '$yearStart – $yearEnd';
  }

  @override
  bool operator ==(Object other) =>
      other is ContentCard &&
      other.slug == slug &&
      other.name == name &&
      other.originalName == originalName &&
      other.typeRaw == typeRaw &&
      other.format == format &&
      other.posterUrl == posterUrl &&
      listEquals(other.genres, genres) &&
      other.seasonsCount == seasonsCount &&
      other.imdbMark == imdbMark &&
      other.yearStart == yearStart &&
      other.yearEnd == yearEnd &&
      other.lastUpdatePage == lastUpdatePage &&
      other.firstReadySeason == firstReadySeason &&
      other.lastReadySeason == lastReadySeason &&
      other.sliderPosterUrl == sliderPosterUrl &&
      other.sliderUrl == sliderUrl &&
      other.shortDescription == shortDescription &&
      other.time == time &&
      other.country == country &&
      other.ageRestrictions == ageRestrictions &&
      other.trailerYoutubeId == trailerYoutubeId &&
      other.averageRating == averageRating &&
      other.ratingsCount == ratingsCount;

  @override
  int get hashCode => Object.hashAll([
    slug,
    name,
    originalName,
    typeRaw,
    format,
    posterUrl,
    Object.hashAll(genres),
    seasonsCount,
    imdbMark,
    yearStart,
    yearEnd,
    lastUpdatePage,
    firstReadySeason,
    lastReadySeason,
    sliderPosterUrl,
    sliderUrl,
    shortDescription,
    time,
    country,
    ageRestrictions,
    trailerYoutubeId,
    averageRating,
    ratingsCount,
  ]);

  @override
  String toString() => 'ContentCard($slug, $typeRaw)';
}
