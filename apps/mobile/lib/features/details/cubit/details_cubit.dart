import 'package:bloc/bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/error_message.dart';
import '../../../core/load_status.dart';
import 'details_state.dart';

class DetailsCubit extends Cubit<DetailsState> {
  DetailsCubit(this._api, this.slug) : super(const DetailsState());

  final KinostrainApi _api;
  final String slug;

  Future<void> load() async {
    emit(const DetailsState(status: LoadStatus.loading));

    try {
      final details = await _api.content(slug);
      if (isClosed) return;
      emit(DetailsState(status: LoadStatus.success, details: details));
    } on KinostrainException catch (error) {
      if (isClosed) return;
      emit(
        DetailsState(status: LoadStatus.failure, error: describeError(error)),
      );
    }
  }
}
