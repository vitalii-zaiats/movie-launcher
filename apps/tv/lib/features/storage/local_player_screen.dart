import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../core/labels.dart';
import '../../platform/box.dart';
import '../../theme/nocturne.dart';

/// A file off one of the box's own drives.
///
/// Separate from both the film player and the live one. There is no catalogue
/// entry behind it — no poster to fade in from, no dub to switch, no position
/// worth storing against a slug — but unlike a broadcast it has a duration, so
/// the arrows seek rather than change anything.
class LocalPlayerScreen extends StatefulWidget {
  const LocalPlayerScreen({required this.file, super.key});

  final BoxFile file;

  static Route<void> route(BoxFile file) =>
      MaterialPageRoute<void>(builder: (_) => LocalPlayerScreen(file: file));

  @override
  State<LocalPlayerScreen> createState() => _LocalPlayerScreenState();
}

class _LocalPlayerScreenState extends State<LocalPlayerScreen> {
  VideoPlayerController? _controller;
  Timer? _hideControls;

  bool _controlsVisible = true;
  bool _opening = true;
  String? _error;

  static const _step = Duration(seconds: 10);
  static const _controlsLinger = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(_open());
  }

  @override
  void dispose() {
    _hideControls?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _open() async {
    final controller = VideoPlayerController.file(File(widget.file.path));

    try {
      await controller.initialize();
    } on Object {
      if (!mounted) return;
      setState(() {
        _opening = false;
        // Almost always a codec the box has no hardware for — an old box and
        // a new encode. Nothing the launcher can do about it, but saying so
        // beats a black screen.
        _error = 'Приставка не програє цей файл';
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

  Future<void> _seek(int steps) async {
    final controller = _controller;
    if (controller == null) return;

    final target = controller.value.position + _step * steps;
    final duration = controller.value.duration;
    await controller.seekTo(
      target < Duration.zero
          ? Duration.zero
          : (target > duration ? duration : target),
    );
    _showControls();
  }

  Future<void> _togglePlay() async {
    final controller = _controller;
    if (controller == null) return;

    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
    _showControls();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.mediaFastForward:
        unawaited(_seek(1));
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.mediaRewind:
        unawaited(_seek(-1));
        return KeyEventResult.handled;
      case LogicalKeyboardKey.select:
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.mediaPlayPause:
        unawaited(_togglePlay());
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.arrowDown:
        _showControls();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (controller != null && widget.file.isVideo)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              ),
            _Overlay(
              file: widget.file,
              controller: controller,
              visible: _controlsVisible || controller == null,
              opening: _opening,
              error: _error,
            ),
          ],
        ),
      ),
    );
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({
    required this.file,
    required this.controller,
    required this.visible,
    required this.opening,
    required this.error,
  });

  final BoxFile file;
  final VideoPlayerController? controller;
  final bool visible;
  final bool opening;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 220),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black.withValues(alpha: 0.85), Colors.transparent],
            stops: const [0, 0.55],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.px(80),
            context.px(60),
            context.px(80),
            context.px(56),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (opening)
                Text(
                  'Відкривається…',
                  style: TextStyle(
                    fontSize: context.sp(20),
                    color: Nocturne.neutral400,
                  ),
                ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(
                    fontSize: context.sp(22),
                    color: context.accentSoft,
                  ),
                ),
              SizedBox(height: context.px(14)),
              Text(
                file.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(30),
                  fontWeight: FontWeight.w500,
                  color: Nocturne.text,
                ),
              ),
              if (controller != null) ...[
                SizedBox(height: context.px(18)),
                _Progress(controller: controller!),
              ],
              SizedBox(height: context.px(16)),
              Text(
                'OK пауза  ·  ←→ 10 секунд  ·  ⌫ назад',
                style: TextStyle(
                  fontSize: context.sp(14),
                  color: Nocturne.neutral600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final duration = value.duration;
        final fraction = duration.inMilliseconds == 0
            ? 0.0
            : (value.position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(context.px(3)),
              child: Stack(
                children: [
                  Container(height: context.px(5), color: Nocturne.neutral800),
                  FractionallySizedBox(
                    widthFactor: fraction,
                    child: Container(
                      height: context.px(5),
                      color: context.accent,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: context.px(10)),
            Row(
              children: [
                Text(
                  timecode(value.position),
                  style: TextStyle(
                    fontSize: context.sp(17),
                    color: Nocturne.neutral300,
                  ),
                ),
                const Spacer(),
                if (!value.isPlaying)
                  Padding(
                    padding: EdgeInsets.only(right: context.px(14)),
                    child: Icon(
                      Icons.pause_rounded,
                      size: context.px(20),
                      color: Nocturne.neutral400,
                    ),
                  ),
                Text(
                  timecode(duration),
                  style: TextStyle(
                    fontSize: context.sp(17),
                    color: Nocturne.neutral500,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
