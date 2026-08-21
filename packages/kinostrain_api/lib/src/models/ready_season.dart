import '../json.dart';

/// Publication progress of a season, as summarised on a catalog card.
///
/// Present as `firstReadySeason` / `lastReadySeason`; both are `null` for
/// content that has nothing published yet.
class ReadySeason {
  const ReadySeason({
    required this.number,
    required this.readyEpisodesCount,
    this.lastReadyEpisode,
    this.lastUrlSuffix,
  });

  factory ReadySeason.fromJson(JsonMap json) => ReadySeason(
    number: json.requireInt('number', owner: 'ReadySeason'),
    readyEpisodesCount: json.intOrNull('readyEpisodesCount') ?? 0,
    lastReadyEpisode: json.intOrNull('lastReadyEpisode'),
    lastUrlSuffix: json.stringOrNull('lastUrlSuffix'),
  );

  /// 1-based season number.
  final int number;

  /// How many episodes of this season are watchable.
  final int readyEpisodesCount;

  /// Number of the newest watchable episode; `null` for films, where the
  /// single "season" carries no episode list.
  final int? lastReadyEpisode;

  /// Path fragment the website appends to the content URL to deep-link the
  /// newest episode, e.g. `season-1/episode-8`.
  final String? lastUrlSuffix;

  JsonMap toJson() => {
    'number': number,
    'readyEpisodesCount': readyEpisodesCount,
    'lastReadyEpisode': lastReadyEpisode,
    'lastUrlSuffix': lastUrlSuffix,
  };

  @override
  bool operator ==(Object other) =>
      other is ReadySeason &&
      other.number == number &&
      other.readyEpisodesCount == readyEpisodesCount &&
      other.lastReadyEpisode == lastReadyEpisode &&
      other.lastUrlSuffix == lastUrlSuffix;

  @override
  int get hashCode =>
      Object.hash(number, readyEpisodesCount, lastReadyEpisode, lastUrlSuffix);

  @override
  String toString() => 'ReadySeason($number, $readyEpisodesCount eps)';
}
