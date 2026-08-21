import '../json.dart';

/// The `meta` block returned by every paginated endpoint.
class PageMeta {
  const PageMeta({
    required this.page,
    required this.perPage,
    required this.total,
    required this.totalPages,
  });

  factory PageMeta.fromJson(JsonMap json) => PageMeta(
    page: json.requireInt('page', owner: 'PageMeta'),
    perPage: json.requireInt('perPage', owner: 'PageMeta'),
    total: json.requireInt('total', owner: 'PageMeta'),
    totalPages: json.requireInt('totalPages', owner: 'PageMeta'),
  );

  /// 1-based index of the returned page.
  final int page;
  final int perPage;

  /// Total number of items across all pages.
  final int total;
  final int totalPages;

  /// Whether [page] + 1 is still a valid page to request.
  bool get hasNextPage => page < totalPages;

  /// The page to request next, or `null` on the last page.
  int? get nextPage => hasNextPage ? page + 1 : null;

  JsonMap toJson() => {
    'page': page,
    'perPage': perPage,
    'total': total,
    'totalPages': totalPages,
  };

  @override
  bool operator ==(Object other) =>
      other is PageMeta &&
      other.page == page &&
      other.perPage == perPage &&
      other.total == total &&
      other.totalPages == totalPages;

  @override
  int get hashCode => Object.hash(page, perPage, total, totalPages);

  @override
  String toString() => 'PageMeta(page $page/$totalPages, total $total)';
}
