import 'package:equatable/equatable.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/load_status.dart';

class HomeState extends Equatable {
  const HomeState({
    this.status = LoadStatus.initial,
    this.type,
    this.slider = const [],
    this.trending = const [],
    this.error,
  });

  final LoadStatus status;

  /// Section the home screen is scoped to; `null` means everything at once.
  final ContentType? type;

  final List<ContentCard> slider;
  final List<ContentCard> trending;
  final String? error;

  HomeState copyWith({
    LoadStatus? status,
    ContentType? type,
    bool clearType = false,
    List<ContentCard>? slider,
    List<ContentCard>? trending,
    String? error,
  }) {
    return HomeState(
      status: status ?? this.status,
      type: clearType ? null : (type ?? this.type),
      slider: slider ?? this.slider,
      trending: trending ?? this.trending,
      error: error,
    );
  }

  @override
  List<Object?> get props => [status, type, slider, trending, error];
}
