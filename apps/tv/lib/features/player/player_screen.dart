import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hls/hls.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:video_player/video_player.dart';

import '../../data/library_store.dart';
import '../../data/stream_resolver.dart';
import '../../theme/nocturne.dart';
import '../../widgets/poster_image.dart';
import 'player_cubit.dart';
import 'widgets/playback_picker.dart';
import 'widgets/player_controls.dart';

/// Playback, grown out of the home screen.
///
/// The route lands on a blurred still of the title's own backdrop and stays
/// there while the stream is found, so the transition never shows a black gap
/// — the video simply fades in over the picture that was already on screen.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    required this.details,
    required this.season,
    this.episode,
    this.resumeAt,
    super.key,
  });

  final ContentDetails details;
  final Season season;
  final int? episode;
  final Duration? resumeAt;

  static Route<void> route({
    required ContentDetails details,
    required Season season,
    int? episode,
    Duration? resumeAt,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, _, _) => BlocProvider(
        create: (context) =>
            PlayerCubit(
              context.read<StreamResolver>(),
              context.read<KinostrainApi>(),
              details.slug,
            )..start(
              seasons: details.seasons,
              seasonNumber: season.number,
              episode: episode,
            ),
        child: PlayerScreen(
          details: details,
          season: season,
          episode: episode,
          resumeAt: resumeAt,
        ),
      ),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: child,
      ),
    );
  }

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _controller;
  Timer? _hideControls;
  Timer? _saveProgress;
  bool _controlsVisible = true;
  bool _videoVisible = false;
  bool _picking = false;
  String? _playbackError;

  /// What the current controller was built for, so a change of episode can be
  /// told from a change of voice-over — one starts from the beginning, the
  /// other picks up where it left off.
  int? _playingSeason;
  int? _playingEpisode;

  /// Where to start. Set from the caller at first, then from the position a
  /// dub switch interrupted — swapping voice-overs should not lose the place.
  late Duration? _resumeAt = widget.resumeAt;

  /// The panel's own focus scope.
  ///
  /// The screen's root `Focus` already holds focus by the time the panel is
  /// inserted, so `autofocus` on its rows never fires — focus has to be moved
  /// across deliberately, or the D-pad keeps talking to the player behind it.
  final _pickerScope = FocusScopeNode(debugLabel: 'picker');
  final _playerFocus = FocusNode(debugLabel: 'player');

  /// How long the controls stay up after the last button press.
  static const _controlsLinger = Duration(seconds: 4);
  static const _seekStep = Duration(seconds: 10);

  @override
  void initState() {
    super.initState();
    // A television should not dim or sleep mid-film, and the system bars have
    // no business over a picture.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _scheduleHide();
  }

  @override
  void dispose() {
    _pickerScope.dispose();
    _playerFocus.dispose();
    _hideControls?.cancel();
    _saveProgress?.cancel();
    unawaited(_persistProgress());
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _start(ResolvedStream stream, {String? url}) async {
    // A dub switch arrives here with something already playing.
    final previous = _controller;
    if (previous != null) {
      setState(() {
        _controller = null;
        _videoVisible = false;
      });
      await previous.dispose();
    }

    final controller = VideoPlayerController.networkUrl(
      // The chosen quality where there is one, and the playlist that lets the
      // player choose where there is not.
      Uri.parse(url ?? stream.url),
      httpHeaders: const {
        // The CDN checks these the same way the embed page does.
        'Referer': 'https://kinostrain.com/',
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 12; BRAVIA) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0 Safari/537.36',
      },
    );

    try {
      await controller.initialize();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _playbackError = 'Потік не відкрився: $error');
      await controller.dispose();
      return;
    }

    if (!mounted) {
      await controller.dispose();
      return;
    }

    final playing = context.read<PlayerCubit>().state;
    _playingSeason = playing.seasonNumber;
    _playingEpisode = playing.episode;

    final resume = _resumeAt;
    if (resume != null &&
        resume > Duration.zero &&
        resume < controller.value.duration) {
      await controller.seekTo(resume);
    }
    await controller.play();

    setState(() {
      _controller = controller;
      _videoVisible = true;
    });

    // Often enough that a power cut loses seconds rather than a film.
    _saveProgress?.cancel();
    _saveProgress = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_persistProgress()),
    );
  }

  Future<void> _persistProgress() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final library = context.read<LibraryStore>();
    final progress = WatchProgress(
      slug: widget.details.slug,
      position: controller.value.position,
      duration: controller.value.duration,
      updatedAt: DateTime.now(),
      season: widget.season.number,
      episode: widget.episode,
    );

    // A film watched to the end leaves the rail rather than sitting at 99%.
    if (progress.isFinished) {
      await library.clearProgress(widget.details.slug);
    } else if (progress.isStarted) {
      await library.saveProgress(progress);
    }
  }

  void _scheduleHide() {
    _hideControls?.cancel();
    _hideControls = Timer(_controlsLinger, () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _showControls() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final controller = _controller;
    if (controller == null) return;

    if (controller.value.isPlaying) {
      await controller.pause();
      // A pause is a stopping point worth surviving a power cut.
      await _persistProgress();
    } else {
      await controller.play();
    }
    if (mounted) _showControls();
  }

  Future<void> _seek(Duration by) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final target = controller.value.position + by;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > controller.value.duration
              ? controller.value.duration
              : target);
    await controller.seekTo(clamped);
    _showControls();
  }

  /// Shows the panel — season, episode and voice-over, whichever apply.
  void _openPicker() {
    final state = context.read<PlayerCubit>().state;
    if (!state.canSwitchDub &&
        !state.canSwitchSeason &&
        state.episodes.isEmpty) {
      _showControls();
      return;
    }
    setState(() => _picking = true);
    // After the frame the panel is built in, so there is a scope to move to.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _picking) _pickerScope.requestFocus();
    });
  }

  void _closePicker() {
    if (!_picking) return;
    setState(() => _picking = false);
    _playerFocus.requestFocus();
  }

  /// Same shape as switching a voice-over: remember the moment, close the
  /// sheet, and let the listener reopen the video at the new address.
  void _chooseQuality(HlsVariant? variant) {
    _resumeAt = _controller?.value.position ?? _resumeAt;
    _closePicker();
    context.read<PlayerCubit>().selectQuality(variant);
    _showControls();
  }

  Future<void> _chooseDub(int index) async {
    final controller = _controller;
    // Come back to the same moment in the other voice-over.
    _resumeAt = controller?.value.position ?? _resumeAt;

    _closePicker();
    await context.read<PlayerCubit>().selectDub(index);
    if (mounted) _showControls();
  }

  /// A different episode is a different film as far as position goes: bank
  /// what was watched of this one, then start the next from the beginning.
  Future<void> _chooseEpisode(int number) async {
    final cubit = context.read<PlayerCubit>();
    await _persistProgress();
    _resumeAt = null;
    _closePicker();
    await cubit.selectEpisode(number);
    if (mounted) _showControls();
  }

  /// The panel stays open across a season change: picking a season is half the
  /// choice, and the episode row underneath is the other half.
  Future<void> _chooseSeason(int number) async {
    final cubit = context.read<PlayerCubit>();
    await _persistProgress();
    _resumeAt = null;
    await cubit.selectSeason(number);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // While the panel is up its own rows own the remote.
    if (_picking) return KeyEventResult.ignored;

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.select:
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.mediaPlayPause:
        unawaited(_togglePlay());
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.mediaTrackNext:
        unawaited(_seek(_seekStep));
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.mediaTrackPrevious:
        unawaited(_seek(-_seekStep));
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        _showControls();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        _openPicker();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<PlayerCubit, PlayerState>(
      listenWhen: (previous, current) =>
          current.status.isSuccess &&
          current.stream != null &&
          // A quality change reopens the video at a different address, the
          // same way a dub switch does.
          (current.playingUrl != previous.playingUrl ||
              current.seasonNumber != _playingSeason ||
              current.episode != _playingEpisode),
      listener: (context, state) =>
          unawaited(_start(state.stream!, url: state.playingUrl)),
      child: Focus(
        focusNode: _playerFocus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              _AmbientBackdrop(details: widget.details),
              if (_controller != null)
                AnimatedOpacity(
                  opacity: _videoVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOut,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _controller!.value.aspectRatio,
                      child: VideoPlayer(_controller!),
                    ),
                  ),
                ),
              BlocBuilder<PlayerCubit, PlayerState>(
                builder: (context, state) => PlayerControls(
                  details: widget.details,
                  episode: state.episode,
                  controller: _controller,
                  visible: _controlsVisible || _controller == null,
                  resolving: state.status.isLoading && _playbackError == null,
                  message: _playbackError ?? state.error,
                  dub: state.stream?.dub,
                  canSwitchDub:
                      state.canSwitchDub ||
                      state.canSwitchSeason ||
                      state.episodes.isNotEmpty,
                ),
              ),
              if (_picking)
                BlocBuilder<PlayerCubit, PlayerState>(
                  builder: (context, state) => PopScope(
                    canPop: false,
                    onPopInvokedWithResult: (didPop, _) {
                      if (!didPop) _closePicker();
                    },
                    child: FocusScope(
                      node: _pickerScope,
                      child: PlaybackPicker(
                        state: state,
                        onSeason: _chooseSeason,
                        onEpisode: _chooseEpisode,
                        onDub: _chooseDub,
                        onQuality: _chooseQuality,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The title's own backdrop, blurred — what the crossfade lands on, and what
/// stays behind a film whose picture is narrower than the panel.
class _AmbientBackdrop extends StatelessWidget {
  const _AmbientBackdrop({required this.details});

  final ContentDetails details;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
          child: PosterImage(url: details.sliderUrl ?? details.posterUrl),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: context.ground.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}
