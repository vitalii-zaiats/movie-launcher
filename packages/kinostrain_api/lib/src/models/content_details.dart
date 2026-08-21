import '../equality.dart';
import '../json.dart';
import 'content_type.dart';
import 'credit.dart';
import 'franchise.dart';
import 'genre.dart';
import 'season.dart';

/// The full payload of `/content/{slug}` — everything the detail page shows.
class ContentDetails {
  const ContentDetails({
    required this.id,
    required this.name,
    required this.originalName,
    required this.slug,
    required this.typeRaw,
    required this.format,
    required this.posterUrl,
    required this.genres,
    required this.seasons,
    required this.cast,
    required this.directors,
    required this.ratingsCount,
    required this.commentsCount,
    this.type,
    this.imdbMark,
    this.averageRating,
    this.sliderUrl,
    this.yearStart,
    this.yearEnd,
    this.ageRestrictions,
    this.shortDescription,
    this.time,
    this.country,
    this.trailerYoutubeId,
    this.franchise,
  });

  factory ContentDetails.fromJson(JsonMap json) {
    const owner = 'ContentDetails';
    final franchise = json.mapOrNull('franchise');
    return ContentDetails(
      id: json.requireInt('id', owner: owner),
      name: json.requireString('name', owner: owner),
      originalName: json.requireString('originalName', owner: owner),
      slug: json.requireString('slug', owner: owner),
      typeRaw: json.requireString('type', owner: owner),
      type: ContentType.tryParse(json.stringOrNull('type')),
      format: json.requireString('format', owner: owner),
      posterUrl: json.requireString('posterUrl', owner: owner),
      genres: json.listOf('genres', Genre.fromJson),
      seasons: json.listOf('seasons', Season.fromJson),
      cast: json.listOf('cast', Credit.fromJson),
      directors: json.listOf('directors', Credit.fromJson),
      ratingsCount: json.intOrNull('ratingsCount') ?? 0,
      commentsCount: json.intOrNull('commentsCount') ?? 0,
      imdbMark: json.doubleOrNull('imdbMark'),
      averageRating: json.intOrNull('averageRating'),
      sliderUrl: json.stringOrNull('sliderUrl'),
      yearStart: json.intOrNull('yearStart'),
      yearEnd: json.intOrNull('yearEnd'),
      ageRestrictions: json.intOrNull('ageRestrictions'),
      shortDescription: json.stringOrNull('shortDescription'),
      time: json.stringOrNull('time'),
      country: json.stringOrNull('country'),
      trailerYoutubeId: json.stringOrNull('trailerYoutubeId'),
      franchise: franchise == null ? null : Franchise.fromJson(franchise),
    );
  }

  /// Numeric id. Required by `/content/{id}/comments`, which does **not**
  /// accept the slug.
  final int id;

  final String name;
  final String originalName;
  final String slug;

  /// Parsed section; `null` for a value unknown to this package, in which
  /// case [typeRaw] still holds the original string.
  final ContentType? type;
  final String typeRaw;

  /// `film` or `serial`.
  final String format;

  final String posterUrl;

  /// Wide backdrop used behind the title on the detail page.
  final String? sliderUrl;

  final List<Genre> genres;

  /// Seasons in ascending order. A film has exactly one, numbered `1`,
  /// carrying the players.
  final List<Season> seasons;

  final List<Credit> cast;
  final List<Credit> directors;

  /// Site rating out of 10 and how many users voted. [averageRating] is
  /// `null` until the first vote.
  final int? averageRating;
  final int ratingsCount;

  /// How many comments `/content/{id}/comments` will return in total.
  final int commentsCount;

  final double? imdbMark;
  final int? yearStart;
  final int? yearEnd;
  final int? ageRestrictions;
  final String? shortDescription;

  /// Localised runtime string, e.g. `1 год 50 хв`.
  final String? time;
  final String? country;
  final String? trailerYoutubeId;

  /// Collection this title belongs to, when there is one.
  final Franchise? franchise;

  bool get isSeries => format == 'serial';

  /// The season carrying playable streams for a film, i.e. the only one.
  Season? get firstSeason => seasons.isEmpty ? null : seasons.first;

  /// Lowest-numbered season that has at least one stream.
  ///
  /// Where a first watch starts. A long-running series often lists every
  /// season it ever had while carrying data for only some of them, so this is
  /// not simply `seasons.first`.
  Season? get firstPlayableSeason {
    Season? found;
    for (final season in seasons) {
      if (season.isPlayable && (found == null || season.number < found.number)) {
        found = season;
      }
    }
    return found;
  }

  /// Highest-numbered season that has at least one stream.
  Season? get latestPlayableSeason {
    Season? found;
    for (final season in seasons) {
      if (season.isPlayable &&
          (found == null || season.number > found.number)) {
        found = season;
      }
    }
    return found;
  }

  /// Whether anything at all can be watched right now.
  bool get isPlayable => seasons.any((season) => season.isPlayable);

  @override
  bool operator ==(Object other) =>
      other is ContentDetails &&
      other.id == id &&
      other.slug == slug &&
      other.name == name &&
      other.originalName == originalName &&
      other.typeRaw == typeRaw &&
      other.format == format &&
      other.posterUrl == posterUrl &&
      other.sliderUrl == sliderUrl &&
      listEquals(other.genres, genres) &&
      listEquals(other.seasons, seasons) &&
      listEquals(other.cast, cast) &&
      listEquals(other.directors, directors) &&
      other.averageRating == averageRating &&
      other.ratingsCount == ratingsCount &&
      other.commentsCount == commentsCount &&
      other.imdbMark == imdbMark &&
      other.yearStart == yearStart &&
      other.yearEnd == yearEnd &&
      other.ageRestrictions == ageRestrictions &&
      other.shortDescription == shortDescription &&
      other.time == time &&
      other.country == country &&
      other.trailerYoutubeId == trailerYoutubeId &&
      other.franchise == franchise;

  @override
  int get hashCode => Object.hashAll([
    id,
    slug,
    name,
    originalName,
    typeRaw,
    format,
    posterUrl,
    sliderUrl,
    Object.hashAll(genres),
    Object.hashAll(seasons),
    Object.hashAll(cast),
    Object.hashAll(directors),
    averageRating,
    ratingsCount,
    commentsCount,
    imdbMark,
    yearStart,
    yearEnd,
    ageRestrictions,
    shortDescription,
    time,
    country,
    trailerYoutubeId,
    franchise,
  ]);

  @override
  String toString() => 'ContentDetails($slug, id $id)';
}
