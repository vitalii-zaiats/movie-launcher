import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:fdroid/fdroid.dart';

import '../../core/load_status.dart';

class FdroidSearchState extends Equatable {
  const FdroidSearchState({
    this.status = LoadStatus.initial,
    this.query = '',
    this.results = const [],
    this.error,
  });

  final LoadStatus status;
  final String query;
  final List<FdroidApp> results;
  final String? error;

  /// One letter matches half the catalogue; two is where the answer starts
  /// being worth the round trip.
  bool get isTooShort => query.trim().length < 2;

  FdroidSearchState copyWith({
    LoadStatus? status,
    String? query,
    List<FdroidApp>? results,
    String? error,
  }) => FdroidSearchState(
    status: status ?? this.status,
    query: query ?? this.query,
    results: results ?? this.results,
    error: error,
  );

  @override
  List<Object?> get props => [status, query, results, error];
}

/// Searching the F-Droid catalogue from a D-pad keyboard.
///
/// The same shape as the film search, and for the same reasons: a remote
/// produces a burst of keystrokes, and an earlier answer must not overwrite a
/// later one.
class FdroidSearchCubit extends Cubit<FdroidSearchState> {
  FdroidSearchCubit(this._client) : super(const FdroidSearchState());

  final FdroidClient _client;

  Timer? _debounce;

  static const _settle = Duration(milliseconds: 350);

  /// Guards against an earlier, slower query overwriting a later one.
  int _requestId = 0;

  void type(String character) => _setQuery(state.query + character);

  void backspace() {
    if (state.query.isEmpty) return;
    _setQuery(state.query.substring(0, state.query.length - 1));
  }

  void clear() => _setQuery('');

  void _setQuery(String query) {
    emit(state.copyWith(query: query));
    _debounce?.cancel();

    if (state.isTooShort) {
      emit(state.copyWith(status: LoadStatus.initial, results: const []));
      return;
    }

    emit(state.copyWith(status: LoadStatus.loading));
    _debounce = Timer(_settle, _run);
  }

  Future<void> _run() async {
    final token = ++_requestId;

    try {
      final results = await _client.search(state.query);
      if (isClosed || token != _requestId) return;
      emit(state.copyWith(status: LoadStatus.success, results: results));
    } on FdroidException catch (error) {
      if (isClosed || token != _requestId) return;
      emit(state.copyWith(status: LoadStatus.failure, error: error.message));
    }
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
