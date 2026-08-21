import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sweet_tv/sweet_tv.dart';
import 'package:video_player/video_player.dart';

import '../../core/labels.dart';
import '../../data/iptv_store.dart';
import '../../theme/nocturne.dart';
import 'live_channel.dart';
import 'tv_cubit.dart';

/// Live television.
///
/// A separate screen from the film player on purpose. A broadcast has no
/// duration, nothing to seek through and no position worth remembering, so
/// almost every control on the other screen would be a lie here — and the
/// arrows mean something else entirely: the next channel, not the next ten
/// seconds.
class LivePlayerScreen extends StatefulWidget {
  const LivePlayerScreen({required this.channel, super.key});

  final LiveChannel channel;

  static Route<void> route({
    required LiveChannel channel,
    required TvCubit cubit,
  }) => MaterialPageRoute<void>(
    builder: (_) => BlocProvider<TvCubit>.value(
      value: cubit,
      child: LivePlayerScreen(channel: channel),
    ),
  );

  @override
  State<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends State<LivePlayerScreen> {
  VideoPlayerController? _controller;
  Timer? _hideControls;

  late LiveChannel _channel = widget.channel;
  bool _controlsVisible = true;

  /// What is on and what follows, when the source has a guide.
  SweetSchedule? _schedule;
  bool _opening = true;
  String? _error;

  /// Channel name and clock linger a little longer than the film player's
  /// controls: on live TV it is the only thing that says what you are watching.
  static const _controlsLinger = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(_open(_channel));
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideControls?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _open(LiveChannel channel) async {
    final store = context.read<IptvStore>();
    final cubit = context.read<TvCubit>();
    final previous = _controller;
    setState(() {
      _channel = channel;
      _controller = null;
      _opening = true;
      _error = null;
      _schedule = null;
    });
    await previous?.dispose();

    unawaited(store.rememberChannel(channel.id));
    // The guide is a separate request and nothing waits on it, so playback
    // starts while it is still in the air.
    unawaited(_loadSchedule(cubit, channel));

    // A playlist entry carries its URL; sweet.tv trades an id for one that
    // expires, so this is asked again on every open rather than remembered.
    final String url;
    try {
      url = await cubit.streamUrl(channel);
    } on SweetTvException catch (error) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _error = error.message;
      });
      return;
    }

    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
    } on Object catch (error) {
      if (kDebugMode) debugPrint('live player: $url failed with $error');
      if (!mounted) return;
      setState(() {
        _opening = false;
        _error = switch (channel) {
          // The commonest cause by far, and invisible without saying so.
          PlaylistChannel(isCleartext: true) =>
            'Канал віддається без шифрування, і система могла його '
                'заблокувати',
          PlaylistChannel() =>
            'Канал не відповідає — у публічних списках це звичайна річ',
          // A curated source that fails is worth more than a shrug: the
          // platform's own message is the only thing that says why.
          SweetLiveChannel() => 'Не вдалося відтворити цей канал',
        };
      });
      await controller.dispose();
      return;
    }

    if (!mounted) {
      await controller.dispose();
      return;
    }

    await controller.play();
    setState(() {
      _controller = controller;
      _opening = false;
    });
    _showControls();
  }

  Future<void> _loadSchedule(TvCubit cubit, LiveChannel channel) async {
    final schedule = await cubit.scheduleFor(channel);
    if (!mounted || schedule == null || _channel.id != channel.id) return;
    setState(() => _schedule = schedule);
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

  void _switch(int step) {
    final next = context.read<TvCubit>().next(_channel, step: step);
    if (next == null) return;
    unawaited(_open(next));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    switch (event.logicalKey) {
      // Arrows change channel here. There is nothing to seek through, and a
      // viewer who presses right expects the next channel, as on any TV.
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.mediaTrackNext:
        _switch(1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.mediaTrackPrevious:
        _switch(-1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.select:
      case LogicalKeyboardKey.enter:
        _showControls();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_controller != null)
              Center(
                child: AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: VideoPlayer(_controller!),
                ),
              ),
            _Overlay(
              channel: _channel,
              schedule: _schedule,
              visible: _controlsVisible || _controller == null,
              opening: _opening,
              error: _error,
              onRetry: () => _open(_channel),
            ),
          ],
        ),
      ),
    );
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({
    required this.channel,
    required this.schedule,
    required this.visible,
    required this.opening,
    required this.error,
    required this.onRetry,
  });

  final LiveChannel channel;
  final SweetSchedule? schedule;
  final bool visible;
  final bool opening;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 320),
      child: IgnorePointer(
        ignoring: !visible,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.7),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.8),
                  ],
                  stops: const [0, 0.3, 0.6, 1],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(context.px(60)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const _LiveBadge(),
                      SizedBox(width: context.px(16)),
                      Flexible(
                        child: Text(
                          channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: context.sp(34),
                            fontWeight: FontWeight.w500,
                            color: Nocturne.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (channel.group != null) ...[
                    SizedBox(height: context.px(6)),
                    Text(
                      channel.group!,
                      style: TextStyle(
                        fontSize: context.sp(17),
                        color: Nocturne.neutral400,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (schedule != null) _Guide(schedule: schedule!),
                  if (opening)
                    Text(
                      'Вмикаємо…',
                      style: TextStyle(
                        fontSize: context.sp(20),
                        color: Nocturne.neutral300,
                      ),
                    )
                  else if (error != null)
                    _Failure(message: error!, onRetry: onRetry),
                  SizedBox(height: context.px(14)),
                  Text(
                    '←→ канал  ·  OK показати  ·  ⌫ назад',
                    style: TextStyle(
                      fontSize: context.sp(14),
                      color: Nocturne.neutral600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is on now, how far through it is, and what follows.
///
/// The one thing a broadcast has that a film does not: a position that is not
/// yours. A film's scrubber says where *you* are; this says where the schedule
/// is, and neither of those is something you can drag.
class _Guide extends StatefulWidget {
  const _Guide({required this.schedule});

  final SweetSchedule schedule;

  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> {
  late Timer _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // Once a minute is enough for a bar that crosses in half an hour, and it
    // keeps a launcher that never closes from waking every second.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.schedule.onAt(_now);
    final next = widget.schedule.afterAt(_now);
    if (now == null && next == null) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.only(bottom: context.px(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (now != null) ...[
            Text(
              now.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: context.sp(22), color: Nocturne.text),
            ),
            SizedBox(height: context.px(8)),
            Row(
              children: [
                Text(
                  '${clockLabel(now.start)} – ${clockLabel(now.stop)}',
                  style: TextStyle(
                    fontSize: context.sp(15),
                    color: Nocturne.neutral500,
                  ),
                ),
                SizedBox(width: context.px(14)),
                SizedBox(
                  width: context.px(420),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(context.px(2)),
                    child: Stack(
                      children: [
                        Container(
                          height: context.px(4),
                          color: Nocturne.neutral800,
                        ),
                        FractionallySizedBox(
                          widthFactor: now.progressAt(_now),
                          child: Container(
                            height: context.px(4),
                            color: context.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (next != null) ...[
            SizedBox(height: context.px(10)),
            Text(
              'Далі о ${clockLabel(next.start)} — ${next.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: context.sp(16),
                color: Nocturne.neutral500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Where a film's scrubber would be. There is no position to draw, so this
/// says the one thing that is true instead.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.px(12),
        vertical: context.px(5),
      ),
      decoration: BoxDecoration(
        color: context.accentTint,
        border: Border.all(color: context.accent, width: context.px(1)),
        borderRadius: BorderRadius.circular(context.px(4)),
      ),
      child: Text(
        'НАЖИВО',
        style: TextStyle(
          fontSize: context.sp(13),
          letterSpacing: context.px(2),
          color: context.accentSoft,
        ),
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          Icons.error_outline_rounded,
          size: context.px(22),
          color: Nocturne.neutral400,
        ),
        SizedBox(width: context.px(12)),
        Flexible(
          child: Text(
            '$message. ←→ перемкне на наступний.',
            style: TextStyle(
              fontSize: context.sp(19),
              color: Nocturne.neutral300,
            ),
          ),
        ),
      ],
    );
  }
}
