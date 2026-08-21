import 'package:bloc/bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/error_message.dart';
import '../../../core/load_status.dart';
import 'home_state.dart';

class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._api) : super(const HomeState());

  final KinostrainApi _api;

  /// Loads the hero slider and the trending rail.
  ///
  /// Both are independent endpoints, so they go out together rather than one
  /// after the other.
  Future<void> load({ContentType? type}) async {
    emit(
      state.copyWith(
        status: LoadStatus.loading,
        type: type,
        clearType: type == null,
      ),
    );

    try {
      final results = await Future.wait([
        _api.slider(type: type),
        _api.trending(type: type),
      ]);

      if (isClosed) return;
      emit(
        state.copyWith(
          status: LoadStatus.success,
          slider: results[0],
          trending: results[1],
        ),
      );
    } on KinostrainException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(status: LoadStatus.failure, error: describeError(error)),
      );
    }
  }

  /// Re-runs the current load, keeping whatever section is selected.
  Future<void> refresh() => load(type: state.type);
}
