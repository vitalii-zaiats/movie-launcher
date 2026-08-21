import '../json.dart';
import 'content_card.dart';

/// One hit from `/search`.
///
/// The payload is a slimmer card than the catalog's — no genres, no season
/// counts — plus the server's own idea of which part of the name matched.
class SearchResult {
  const SearchResult({required this.card, this.highlightedName});

  factory SearchResult.fromJson(JsonMap json) => SearchResult(
    card: ContentCard.fromJson(json),
    highlightedName: json.mapOrNull('highlight')?.stringOrNull('name'),
  );

  final ContentCard card;

  /// The title with the matched span wrapped in `<mark>` tags, e.g.
  /// `Дріт <mark>мерця</mark>`. `null` when the API marked nothing — it does
  /// not always, so never rely on this being present.
  final String? highlightedName;

  /// The name split into runs, each flagged with whether the server matched it.
  ///
  /// Falls back to the plain name as a single unmatched run, so a caller can
  /// render one way whether or not a highlight came back.
  List<NameSpan> nameSpans() {
    final marked = highlightedName;
    if (marked == null) return [NameSpan(card.name, matched: false)];

    const openTag = '<mark>';
    const closeTag = '</mark>';

    final spans = <NameSpan>[];
    var rest = marked;
    while (true) {
      final open = rest.indexOf(openTag);
      if (open < 0) break;
      final close = rest.indexOf(closeTag, open);
      if (close < 0) break;

      if (open > 0) {
        spans.add(NameSpan(rest.substring(0, open), matched: false));
      }
      spans.add(
        NameSpan(rest.substring(open + openTag.length, close), matched: true),
      );
      rest = rest.substring(close + closeTag.length);
    }
    if (rest.isNotEmpty) spans.add(NameSpan(rest, matched: false));

    return spans.isEmpty ? [NameSpan(card.name, matched: false)] : spans;
  }

  @override
  bool operator ==(Object other) =>
      other is SearchResult &&
      other.card == card &&
      other.highlightedName == highlightedName;

  @override
  int get hashCode => Object.hash(card, highlightedName);

  @override
  String toString() => 'SearchResult(${card.slug})';
}

/// A run of a search hit's title, and whether the server matched it.
class NameSpan {
  const NameSpan(this.text, {required this.matched});

  final String text;

  /// Draw this run in the accent when true — it is what the query hit.
  final bool matched;

  @override
  bool operator ==(Object other) =>
      other is NameSpan && other.text == text && other.matched == matched;

  @override
  int get hashCode => Object.hash(text, matched);

  @override
  String toString() => matched ? '[$text]' : text;
}
