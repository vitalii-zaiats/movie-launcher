import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/error_message.dart';
import '../../../core/load_status.dart';
import 'catalog_state.dart';

class CatalogCubit extends Cubit<CatalogState> {
  CatalogCubit(this._api) : super(const CatalogState());

  final KinostrainApi _api;

  /// Incremented on every user-driven reload. A response whose token no longer
  /// matches belongs to a filter the user has already moved away from, and is
  /// dropped instead of overwriting fresher results.
  int _requestId = 0;

  /// First load: filter vocabulary and page one, together.
  Future<void> start() async {
    if (state.filters == null) {
      unawaited(_loadFilters());
    }
    await _loadFirstPage();
  }

  Future<void> changeType(ContentType type) {
    if (type == state.type) return Future.value();
    // Genre slugs are per-section, so a stale one would filter to nothing.
    emit(state.copyWith(type: type, clearGenre: true, clearYear: true));
    return _loadFirstPage();
  }

  Future<void> setGenre(String? slug) {
    if (slug == state.genreSlug) return Future.value();
    emit(state.copyWith(genreSlug: slug, clearGenre: slug == null));
    return _loadFirstPage();
  }

  Future<void> setYear(String? slug) {
    if (slug == state.yearSlug) return Future.value();
    emit(state.copyWith(yearSlug: slug, clearYear: slug == null));
    return _loadFirstPage();
  }

  Future<void> clearFilters() {
    if (!state.hasActiveFilters) return Future.value();
    emit(state.copyWith(clearGenre: true, clearYear: true));
    return _loadFirstPage();
  }

  Future<void> refresh() => _loadFirstPage();

  Future<void> retry() async {
    if (state.filters == null) unawaited(_loadFilters());
    await _loadFirstPage();
  }

  /// Appends the next page. Safe to call from a scroll listener: it ignores
  /// re-entry and does nothing on the last page.
  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.canLoadMore) return;

    final token = _requestId;
    final nextPage = state.meta!.nextPage!;
    emit(state.copyWith(isLoadingMore: true));

    try {
      final page = await _fetch(nextPage);
      if (isClosed || token != _requestId) return;
      emit(
        state.copyWith(
          items: [...state.items, ...page.items],
          meta: page.meta,
          isLoadingMore: false,
        ),
      );
    } on KinostrainException {
      if (isClosed || token != _requestId) return;
      // Keep what is on screen; the footer offers another attempt.
      emit(state.copyWith(isLoadingMore: false));
    }
  }

  Future<void> _loadFirstPage() async {
    final token = ++_requestId;
    emit(state.copyWith(status: LoadStatus.loading, isLoadingMore: false));

    try {
      final page = await _fetch(1);
      if (isClosed || token != _requestId) return;
      emit(
        state.copyWith(
          status: LoadStatus.success,
          items: page.items,
          meta: page.meta,
        ),
      );
    } on KinostrainException catch (error) {
      if (isClosed || token != _requestId) return;
      emit(
        state.copyWith(
          status: LoadStatus.failure,
          items: const [],
          error: describeError(error),
        ),
      );
    }
  }

  Future<void> _loadFilters() async {
    try {
      final filters = await _api.catalogFilters();
      if (isClosed) return;
      emit(state.copyWith(filters: filters));
    } on KinostrainException {
      // The grid works without the filter bar; leave it collapsed.
    }
  }

  Future<Paginated<ContentCard>> _fetch(int page) => _api.catalog(
    type: state.type,
    page: page,
    genres: state.genreSlug == null ? null : [state.genreSlug!],
    year: state.yearSlug,
  );
}
