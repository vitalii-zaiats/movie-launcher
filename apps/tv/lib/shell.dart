import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import 'data/library_store.dart';
import 'data/settings_store.dart';
import 'features/ambient/ambient_screen.dart';
import 'features/home/home_cubit.dart';
import 'features/home/home_screen.dart';
import 'features/home/home_state.dart';
import 'platform/box.dart';
import 'platform/box_for_platform.dart';

/// What the box shows when it has nothing else to show.
///
/// Holds the three things that belong to the launcher rather than to any one
/// screen: what HOME does, what happens after a while of nothing, and the
/// events the box sends unprompted.
class LauncherShell extends StatefulWidget {
  const LauncherShell({super.key});

  @override
  State<LauncherShell> createState() => _LauncherShellState();
}

class _LauncherShellState extends State<LauncherShell> {
  final _box = platformBox;

  /// How long the box sits untouched before the launcher gets out of the way,
  /// as chosen in settings. Zero minutes means never.
  Duration? get _idleAfter {
    final minutes = context.read<SettingsStore>().value.idleMinutes;
    return minutes > 0 ? Duration(minutes: minutes) : null;
  }

  final _scrollController = ScrollController();
  final _navigator = GlobalKey<NavigatorState>();

  StreamSubscription<BoxEvent>? _events;
  Timer? _idle;
  bool _ambient = false;

  HomeCubit? _home;

  @override
  void initState() {
    super.initState();
    _events = _box.events().listen(_onBoxEvent);
    _restartIdleTimer();

    // A preferred display mode is an attribute of a window, not a system
    // setting: it lasts as long as the window does, so the box goes back to
    // its own choice on every restart unless this is asked for again.
    final mode = context.read<SettingsStore>().value.preferredModeId;
    if (mode != 0) unawaited(_box.preferMode(mode));
  }

  @override
  void dispose() {
    _events?.cancel();
    _idle?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _onBoxEvent(BoxEvent event) {
    switch (event) {
      case HomePressed():
        _goHome();
      case PackagesChanged():
        // The apps screen reads the list when it opens, so there is nothing to
        // refresh here — the event matters only while that screen is up, and it
        // rebuilds on its own next time.
        break;
      case LinkChanged(:final link):
        _home?.setLink(link);
        // A box that has just come back online has an empty home screen behind
        // whatever failed while it was off.
        if (!event.isOffline && (_home?.state.status.isFailure ?? false)) {
          unawaited(_home?.refresh());
        }
    }
  }

  /// HOME: close whatever is open and put the rails back at the top.
  void _goHome() {
    setState(() => _ambient = false);
    _navigator.currentState?.popUntil((route) => route.isFirst);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
    _restartIdleTimer();
  }

  void _restartIdleTimer() {
    _idle?.cancel();
    final after = _idleAfter;
    if (after == null) return;
    _idle = Timer(after, () {
      if (mounted) setState(() => _ambient = true);
    });
  }

  /// Any key press is activity — including the one that wakes the box from the
  /// idle screen, which is why this runs before the screens see it.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) _restartIdleTimer();
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _onKey,
      canRequestFocus: false,
      skipTraversal: true,
      child: BlocProvider(
        create: (context) {
          final cubit = HomeCubit(
            context.read<KinostrainApi>(),
            context.read<LibraryStore>(),
            context.read<SettingsStore>(),
          )..load();
          _home = cubit;
          return cubit;
        },
        child: Stack(
          children: [
            // Android's back button is delivered to the *root* navigator,
            // which holds only this shell — so without this the nested one
            // never hears it and BACK does nothing on every screen it owns.
            NavigatorPopHandler(
              // `maybePop`, never `pop`: a plain pop closes the route without
              // asking, and a screen with its own `PopScope` — the file
              // browser walking up a directory — never hears the press at all.
              onPopWithResult: (_) => _navigator.currentState?.maybePop(),
              child: Navigator(
                key: _navigator,
                onGenerateRoute: (settings) => MaterialPageRoute<void>(
                  settings: settings,
                  builder: (context) =>
                      HomeScreen(scrollController: _scrollController),
                ),
              ),
            ),
            if (_ambient)
              Positioned.fill(
                child: BlocBuilder<HomeCubit, HomeState>(
                  builder: (context, state) => AmbientScreen(
                    resumeTitle: state.resume.isEmpty
                        ? null
                        : '${state.resume.first.card.name} · '
                              '${(state.resume.first.progress.fraction * 100).round()}%',
                    onWake: _goHome,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
