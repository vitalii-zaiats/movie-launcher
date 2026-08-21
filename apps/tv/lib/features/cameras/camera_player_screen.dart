import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../data/camera_store.dart';
import '../../theme/nocturne.dart';

/// One camera, full screen.
///
/// A third player, and for the same reason as the second: a camera has no
/// duration, no position and nothing to seek through, and the one thing worth
/// showing over it is which camera it is. RTSP goes through the same ExoPlayer
/// as everything else — `video_player` ships the RTSP module.
class CameraPlayerScreen extends StatefulWidget {
  const CameraPlayerScreen({required this.camera, super.key});

  final Camera camera;

  static Route<void> route(Camera camera) => MaterialPageRoute<void>(
    builder: (_) => CameraPlayerScreen(camera: camera),
  );

  @override
  State<CameraPlayerScreen> createState() => _CameraPlayerScreenState();
}

class _CameraPlayerScreenState extends State<CameraPlayerScreen> {
  VideoPlayerController? _controller;
  Timer? _hide;

  bool _labelVisible = true;
  bool _opening = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(_open());
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _open() async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.camera.url),
    );

    try {
      await controller.initialize();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _error = widget.camera.isRtsp
            // The three that account for almost every failure, in the order
            // they are worth checking.
            ? 'Камера не відповіла. Перевірте адресу, логін і пароль, і чи '
                  'приставка в тій самій мережі.\n\n$error'
            : 'Приставка програє лише RTSP. Адреса має починатися з rtsp://';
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
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _labelVisible = false);
    });
  }

  void _show() {
    if (!_labelVisible) setState(() => _labelVisible = true);
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent) _show();
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (controller != null)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              ),
            AnimatedOpacity(
              opacity: _labelVisible || controller == null ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: Padding(
                padding: EdgeInsets.all(context.px(60)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.camera.name,
                      style: TextStyle(
                        fontSize: context.sp(30),
                        fontWeight: FontWeight.w500,
                        color: Nocturne.text,
                      ),
                    ),
                    if (_opening) ...[
                      SizedBox(height: context.px(10)),
                      Text(
                        'Підключаюсь…',
                        style: TextStyle(
                          fontSize: context.sp(20),
                          color: Nocturne.neutral400,
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      SizedBox(height: context.px(14)),
                      SizedBox(
                        width: context.px(1100),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            fontSize: context.sp(18),
                            height: 1.4,
                            color: context.accentSoft,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      'OK показати назву  ·  ⌫ назад',
                      style: TextStyle(
                        fontSize: context.sp(14),
                        color: Nocturne.neutral600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
