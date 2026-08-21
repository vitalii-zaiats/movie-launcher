import 'package:equatable/equatable.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/load_status.dart';

class CatalogState extends Equatable {
  const CatalogState({
    this.status = LoadStatus.initial,
    this.filters,
    this.type = ContentType.movie,
    this.genreSlug,
    this.yearSlug,
    this.items = const [],
    this.meta,
    this.isLoadingMore = false,
    this.error,
  });

  /// Status of the current first-page load. Stays `success` while another
  /// page is appended — that is what [isLoadingMore] is for.
  final LoadStatus status;

  /// Filter vocabulary, fetched once and reused for every section.
  final CatalogFilters? filters;

  final ContentType type;
  final String? genreSlug;
  final String? yearSlug;

  final List<ContentCard> items;
  final PageMeta? meta;
  final bool isLoadingMore;
  final String? error;

  /// Genres and years for the section currently selected.
  ContentTypeFilters? get sectionFilters => filters?[type];

  bool get canLoadMore => meta?.hasNextPage ?? false;

  bool get hasActiveFilters => genreSlug != null || yearSlug != null;

  /// Resolved genre object for the selected slug, when the vocabulary is in.
  Genre? get selectedGenre =>
      genreSlug == null ? null : sectionFilters?.genreBySlug(genreSlug!);

  CatalogState copyWith({
    LoadStatus? status,
    CatalogFilters? filters,
    ContentType? type,
    String? genreSlug,
    bool clearGenre = false,
    String? yearSlug,
    bool clearYear = false,
    List<ContentCard>? items,
    PageMeta? meta,
    bool? isLoadingMore,
    String? error,
  }) {
    return CatalogState(
      status: status ?? this.status,
      filters: filters ?? this.filters,
      type: type ?? this.type,
      genreSlug: clearGenre ? null : (genreSlug ?? this.genreSlug),
      yearSlug: clearYear ? null : (yearSlug ?? this.yearSlug),
      items: items ?? this.items,
      meta: meta ?? this.meta,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: error,
    );
  }

  @override
  List<Object?> get props => [
    status,
    filters,
    type,
    genreSlug,
    yearSlug,
    items,
    meta,
    isLoadingMore,
    error,
  ];
}
