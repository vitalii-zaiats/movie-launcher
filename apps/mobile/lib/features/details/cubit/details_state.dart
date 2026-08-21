import 'package:equatable/equatable.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/load_status.dart';

class DetailsState extends Equatable {
  const DetailsState({
    this.status = LoadStatus.initial,
    this.details,
    this.error,
  });

  final LoadStatus status;
  final ContentDetails? details;
  final String? error;

  @override
  List<Object?> get props => [status, details, error];
}
