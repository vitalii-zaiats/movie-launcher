import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:video_player/video_player.dart';

import '../../../core/labels.dart';
import '../../../theme/nocturne.dart';

/// The overlay over the picture: what is playing, where it is, and what the
/// remote does. Fades out four seconds after the last press.
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    required this.details,
    required this.controller,
    required this.visible,
    required this.resolving,
    this.canSwitchDub = false,
    this.episode,
    this.message,
    this.dub,
    super.key,
  });

  final ContentDetails details;
  final VideoPlayerController? controller;
  final bool visible;

  /// The stream is still being looked up.
  final bool resolving;

  /// A failure worth showing instead of the controls.
  final String? message;

  /// Which dub is playing, when one is known.
  final String? dub;

  /// Whether the title offers more than one voice-over.
  final bool canSwitchDub;

  final int? episode;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The copy sits over a gradient so it stays legible whatever frame
            // it lands on.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.65),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.80),
                  ],
                  stops: const [0, 0.28, 0.62, 1],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(context.px(60)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    details.name,
                    style: TextStyle(
                      fontSize: context.sp(34),
                      fontWeight: FontWeight.w500,
                      color: Nocturne.text,
                    ),
                  ),
                  SizedBox(height: context.px(6)),
                  Text(
                    metaLine([
                      episode == null ? null : 'Серія $episode',
                      details.genres.isEmpty ? null : details.genres.first.name,
                      details.yearStart?.toString(),
                      dub,
                    ]),
                    style: TextStyle(
                      fontSize: context.sp(17),
                      color: Nocturne.neutral400,
                    ),
                  ),
                  const Spacer(),
                  if (message != null)
                    _Notice(text: message!)
                  else if (resolving)
                    const _Notice(text: 'Шукаємо потік…')
                  else if (controller != null)
                    _Progress(controller: controller!),
                  SizedBox(height: context.px(14)),
                  Text(
                    canSwitchDub
                        ? 'OK пауза  ·  ←→ перемотати 10 с  ·  ↓ озвучка  ·  ⌫ назад'
                        : 'OK пауза  ·  ←→ перемотати 10 с  ·  ⌫ назад',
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

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: context.sp(20), color: Nocturne.neutral300),
  );
}

/// The scrubber, driven straight off the controller rather than off a cubit —
/// it changes every frame and nothing else needs to know.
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
            : value.position.inMilliseconds / duration.inMilliseconds;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!value.isPlaying) ...[
              Text(
                'ПАУЗА',
                style: TextStyle(
                  fontSize: context.sp(14),
                  letterSpacing: context.px(3),
                  color: context.accentSoft,
                ),
              ),
              SizedBox(height: context.px(10)),
            ],
            Row(
              children: [
                Text(
                  timecode(value.position),
                  style: TextStyle(
                    fontSize: context.sp(16),
                    color: Nocturne.neutral300,
                  ),
                ),
                SizedBox(width: context.px(16)),
                Expanded(
                  child: Stack(
                    children: [
                      Container(
                        height: context.px(4),
                        decoration: BoxDecoration(
                          color: Nocturne.neutral800,
                          borderRadius: BorderRadius.circular(context.px(2)),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: fraction.clamp(0.0, 1.0),
                        child: Container(
                          height: context.px(4),
                          decoration: BoxDecoration(
                            color: context.accent,
                            borderRadius: BorderRadius.circular(context.px(2)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: context.px(16)),
                Text(
                  timecode(duration),
                  style: TextStyle(
                    fontSize: context.sp(16),
                    color: Nocturne.neutral300,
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
