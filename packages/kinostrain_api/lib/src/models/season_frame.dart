import '../json.dart';

/// A still or backdrop image attached to a season.
class SeasonFrame {
  const SeasonFrame({
    required this.url,
    required this.source,
    required this.position,
    this.episodeNumber,
  });

  factory SeasonFrame.fromJson(JsonMap json) => SeasonFrame(
    url: json.requireString('url', owner: 'SeasonFrame'),
    source: json.stringOrNull('source') ?? '',
    position: json.intOrNull('position') ?? 0,
    episodeNumber: json.intOrNull('episodeNumber'),
  );

  final String url;

  /// Where the image came from. Only `backdrop` appears in captured traffic.
  final String source;

  /// Sort order within the season's frame list.
  final int position;

  /// Episode this frame belongs to, when it is an episode still rather than a
  /// season-wide backdrop.
  final int? episodeNumber;

  @override
  bool operator ==(Object other) =>
      other is SeasonFrame &&
      other.url == url &&
      other.source == source &&
      other.position == position &&
      other.episodeNumber == episodeNumber;

  @override
  int get hashCode => Object.hash(url, source, position, episodeNumber);

  @override
  String toString() => 'SeasonFrame($url)';
}
