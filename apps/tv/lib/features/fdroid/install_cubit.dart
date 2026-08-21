import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:fdroid/fdroid.dart';

import '../../data/apk_downloader.dart';
import '../../platform/box.dart';
import '../../platform/box_for_platform.dart';

/// Where one app's install has got to.
enum InstallPhase {
  /// Asking the catalogue what builds exist.
  looking,

  /// A build this box can run, waiting on the owner.
  ready,

  /// The catalogue has the app, but nothing built for this box.
  unsupported,

  downloading,

  /// Downloaded and handed to the system installer, which is now asking.
  handedOver,

  failed,
}

class InstallState extends Equatable {
  const InstallState({
    this.phase = InstallPhase.looking,
    this.release,
    this.received = 0,
    this.total,
    this.error,
    this.needsPermission = false,
  });

  final InstallPhase phase;

  /// The build chosen for this box, once one has been.
  final FdroidRelease? release;

  final int received;
  final int? total;

  final String? error;

  /// The owner has not allowed this launcher to offer apps for install yet.
  final bool needsPermission;

  /// 0–1, or null while the server has not said how much is coming.
  double? get fraction =>
      total == null || total! <= 0 ? null : (received / total!).clamp(0.0, 1.0);

  bool get isBusy =>
      phase == InstallPhase.looking || phase == InstallPhase.downloading;

  InstallState copyWith({
    InstallPhase? phase,
    FdroidRelease? release,
    int? received,
    int? total,
    String? error,
    bool? needsPermission,
  }) => InstallState(
    phase: phase ?? this.phase,
    release: release ?? this.release,
    received: received ?? this.received,
    total: total ?? this.total,
    error: error,
    needsPermission: needsPermission ?? this.needsPermission,
  );

  @override
  List<Object?> get props => [
    phase,
    release,
    received,
    total,
    error,
    needsPermission,
  ];
}

/// Getting one app from the catalogue onto the box.
///
/// Three steps that each fail differently: find a build this box can run, pull
/// it down, hand it to the system installer. The last one is where the owner
/// is asked — this launcher never installs anything by itself, and the screen
/// says so.
class InstallCubit extends Cubit<InstallState> {
  InstallCubit(this._client, this._downloader, this.app, {Box? box})
    : _box = box ?? platformBox,
      super(const InstallState());

  final FdroidClient _client;
  final ApkDownloader _downloader;
  final Box _box;
  final FdroidApp app;

  Completer<void>? _cancel;

  /// Asks the catalogue what it has, and picks the build for this box.
  Future<void> look() async {
    emit(const InstallState());

    try {
      final abis = await _box.abis();
      final package = await _client.package(app.packageName);
      if (isClosed) return;

      final release = package.bestFor(abis);
      if (release == null) {
        emit(
          state.copyWith(
            phase: InstallPhase.unsupported,
            error: abis.isEmpty
                ? 'Не вдалося дізнатися архітектуру приставки'
                : 'Немає збірки для ${abis.first}',
          ),
        );
        return;
      }

      emit(
        state.copyWith(
          phase: InstallPhase.ready,
          release: release,
          needsPermission: !await _box.canInstall(),
        ),
      );
    } on FdroidException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(phase: InstallPhase.failed, error: error.message));
    }
  }

  /// Opens the settings screen that lets this launcher offer apps for install.
  Future<void> grantPermission() async {
    await _box.requestInstall();
    if (isClosed) return;
    // The answer arrives on another screen; re-checking on return is what the
    // button underneath is for.
    emit(state.copyWith(needsPermission: !await _box.canInstall()));
  }

  Future<void> download() async {
    final release = state.release;
    if (release == null || state.phase == InstallPhase.downloading) return;

    _cancel = Completer<void>();
    emit(state.copyWith(phase: InstallPhase.downloading, received: 0));

    try {
      final file = await _downloader.download(
        release.apkUrl,
        directory: await _box.stagingDir(),
        fileName: '${app.packageName}_${release.versionCode}.apk',
        cancelled: _cancel!.future,
        onProgress: (progress) {
          if (isClosed) return;
          emit(
            state.copyWith(received: progress.received, total: progress.total),
          );
        },
      );
      if (isClosed) return;

      final handed = await _box.install(file.path);
      if (isClosed) return;

      emit(
        handed
            ? state.copyWith(phase: InstallPhase.handedOver)
            : state.copyWith(
                phase: InstallPhase.failed,
                error: 'На приставці немає системного встановлювача',
              ),
      );
    } on DownloadException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          phase: InstallPhase.ready,
          error: error.message == 'скасовано' ? null : error.message,
        ),
      );
    }
  }

  /// Stops a download in progress and throws the part-file away.
  void cancel() {
    if (_cancel?.isCompleted == false) _cancel!.complete();
  }

  @override
  Future<void> close() {
    cancel();
    return super.close();
  }
}
