import '../equality.dart';
import '../json.dart';
import 'episode.dart';
import 'player_source.dart';
import 'season_frame.dart';

/// A season of a series, or the single pseudo-season a film is wrapped in.
///
/// The API ships streams in two different shapes under the same `playerData`
/// key. A film's map is keyed by provider (`{"ashdi": [...]}`); a series' map
/// is keyed by **episode number**, with the provider map one level further in
/// (`{"1": {"ashdi": [...]}}`). Both are parsed here and reach callers through
/// the same [sourcesFor] / [availablePlayers] pair, which take an optional
/// episode.
class Season {
  const Season({
    required this.id,
    required this.number,
    required this.description,
    required this.shortDescription,
    required this.frames,
    required this.playerData,
    required this.episodePlayers,
    required this.players,
    required this.rightsBlocked,
    required this.readyEpisodesCount,
    required this.episodes,
    this.releaseDate,
    this.posterUrl,
    this.trailerYoutubeId,
    this.lastReadyEpisode,
    this.urlSuffixes,
    this.lastUrlSuffix,
  });

  factory Season.fromJson(JsonMap json) {
    const owner = 'Season';
    final raw = json.mapOrNull('playerData') ?? const <String, dynamic>{};

    // Episode-keyed when every key is a number. An empty map is neither shape,
    // and falls through as a film with no streams.
    final episodic =
        raw.isNotEmpty && raw.keys.every((key) => int.tryParse(key) != null);

    return Season(
      id: json.requireInt('id', owner: owner),
      number: json.requireInt('number', owner: owner),
      description: json.stringOrNull('description') ?? '',
      shortDescription: json.stringOrNull('shortDescription') ?? '',
      frames: json.listOf('frames', SeasonFrame.fromJson),
      playerData: episodic ? const {} : _providers(raw),
      episodePlayers: episodic
          ? {
              for (final entry in raw.entries)
                int.parse(entry.key): _providers(
                  entry.value is Map
                      ? (entry.value as Map).cast<String, dynamic>()
                      : const {},
                ),
            }
          : const {},
      players: json.stringList('players'),
      rightsBlocked: json.boolOr('rightsBlocked'),
      readyEpisodesCount: json.intOrNull('readyEpisodesCount') ?? 0,
      episodes: json.listOf('episodes', Episode.fromJson),
      releaseDate: json.dateTimeOrNull('releaseDate'),
      posterUrl: json.stringOrNull('posterUrl'),
      trailerYoutubeId: json.stringOrNull('trailerYoutubeId'),
      lastReadyEpisode: json.intOrNull('lastReadyEpisode'),
      urlSuffixes: json.stringListOrNull('urlSuffixes'),
      lastUrlSuffix: json.stringOrNull('lastUrlSuffix'),
    );
  }

  static Map<String, List<PlayerSource>> _providers(JsonMap raw) {
    final providers = <String, List<PlayerSource>>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! List) continue;
      providers[entry.key] = <PlayerSource>[
        for (final item in value)
          if (item is Map) PlayerSource.fromJson(item.cast<String, dynamic>()),
      ];
    }
    return providers;
  }

  final int id;

  /// 1-based season number. Films expose a single season numbered `1`.
  final int number;

  final String description;
  final String shortDescription;

  /// Backdrops and episode stills.
  final List<SeasonFrame> frames;

  /// Streams by provider for a film-shaped season. Empty for a series — see
  /// [episodePlayers].
  final Map<String, List<PlayerSource>> playerData;

  /// Streams by episode number, then by provider. Empty for a film.
  final Map<int, Map<String, List<PlayerSource>>> episodePlayers;

  /// Provider keys the site is willing to show, in display order, e.g.
  /// `['ashdi', 'tortuga', 'vidsrc']`. A provider listed here may still carry
  /// no stream — use [availablePlayers] for what is really playable.
  final List<String> players;

  /// Playback is withheld for rights reasons.
  final bool rightsBlocked;

  /// The episode list. Empty for a film, and for a season the API has not
  /// filled in yet.
  final List<Episode> episodes;

  final int readyEpisodesCount;
  final DateTime? releaseDate;
  final String? posterUrl;
  final String? trailerYoutubeId;
  final int? lastReadyEpisode;

  /// Deep-link suffixes for the episodes of this season. Always `null` in
  /// captured traffic, so the element shape is unverified.
  final List<String>? urlSuffixes;

  final String? lastUrlSuffix;

  /// Whether the API actually filled this season in.
  ///
  /// `/content/{slug}` returns the full list of a series' seasons but the
  /// episodes and players of only one; the rest arrive from
  /// `/content/{slug}?season=N`. Until then they come back with no players, no
  /// episodes and no streams — which reads exactly like a season with nothing
  /// to watch, and is not the same thing at all.
  bool get isLoaded =>
      players.isNotEmpty ||
      episodes.isNotEmpty ||
      playerData.isNotEmpty ||
      episodePlayers.isNotEmpty;

  /// Whether streams are addressed per episode rather than per season.
  bool get isEpisodic => episodePlayers.isNotEmpty;

  /// Episode numbers that actually have a stream, ascending.
  List<int> get playableEpisodes {
    final numbers =
        episodePlayers.entries
            .where((e) => e.value.values.any((sources) => sources.isNotEmpty))
            .map((e) => e.key)
            .toList()
          ..sort();
    return numbers;
  }

  /// The provider map for [episode], or for the season itself when the season
  /// is film-shaped. Falls back to the first playable episode when an episodic
  /// season is asked without one.
  Map<String, List<PlayerSource>> _mapFor(int? episode) {
    if (!isEpisodic) return playerData;
    if (episode != null) return episodePlayers[episode] ?? const {};
    final first = playableEpisodes.firstOrNull;
    return first == null ? const {} : episodePlayers[first]!;
  }

  /// Provider keys that really carry at least one stream, in the order
  /// [players] lists them.
  List<String> availablePlayers({int? episode}) {
    final map = _mapFor(episode);
    final ordered = <String>[
      for (final key in players)
        if (map[key]?.isNotEmpty ?? false) key,
    ];
    // A provider that ships a stream without being listed in `players` still
    // plays; keep it rather than hiding it.
    final extra = map.entries
        .where((e) => e.value.isNotEmpty && !ordered.contains(e.key))
        .map((e) => e.key);
    return [...ordered, ...extra];
  }

  /// All streams of [provider], or an empty list when it offers none.
  List<PlayerSource> sourcesFor(String provider, {int? episode}) =>
      _mapFor(episode)[provider] ?? const [];

  /// Whether anything is playable right now — the whole season for a film, any
  /// episode for a series.
  bool get isPlayable {
    if (rightsBlocked) return false;
    if (isEpisodic) return playableEpisodes.isNotEmpty;
    return playerData.values.any((sources) => sources.isNotEmpty);
  }

  @override
  bool operator ==(Object other) =>
      other is Season &&
      other.id == id &&
      other.number == number &&
      other.description == description &&
      other.shortDescription == shortDescription &&
      listEquals(other.frames, frames) &&
      mapEquals(other.playerData, playerData) &&
      listEquals(other.players, players) &&
      listEquals(other.episodes, episodes) &&
      other.rightsBlocked == rightsBlocked &&
      other.readyEpisodesCount == readyEpisodesCount &&
      other.releaseDate == releaseDate &&
      other.posterUrl == posterUrl &&
      other.trailerYoutubeId == trailerYoutubeId &&
      other.lastReadyEpisode == lastReadyEpisode &&
      listEquals(other.urlSuffixes, urlSuffixes) &&
      other.lastUrlSuffix == lastUrlSuffix &&
      listEquals(other.playableEpisodes, playableEpisodes);

  @override
  int get hashCode => Object.hashAll([
    id,
    number,
    description,
    shortDescription,
    Object.hashAll(frames),
    Object.hashAll(players),
    Object.hashAll(episodes),
    rightsBlocked,
    readyEpisodesCount,
    releaseDate,
    posterUrl,
    trailerYoutubeId,
    lastReadyEpisode,
    lastUrlSuffix,
  ]);

  @override
  String toString() => isEpisodic
      ? 'Season($number, ${playableEpisodes.length} playable episodes)'
      : 'Season($number, ${availablePlayers().length} players)';
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
