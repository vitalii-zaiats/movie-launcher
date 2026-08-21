import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/camera_store.dart';
import '../../theme/nocturne.dart';
import '../../widgets/chip_row.dart';
import '../../widgets/dpad_keyboard.dart';
import '../../widgets/focusable.dart';
import '../../widgets/status_views.dart';
import '../playlists/name_entry_screen.dart';
import 'camera_player_screen.dart';

/// The cameras on this network, as somebody typed them in.
///
/// One at a time rather than a wall of them: every live stream is a decoder,
/// and a television box has two or three before it starts dropping frames.
/// A grid that stutters is worse than a list that does not.
class CamerasScreen extends StatelessWidget {
  const CamerasScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const CamerasScreen());

  @override
  Widget build(BuildContext context) {
    final store = context.read<CameraStore>();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.px(80),
            context.px(48),
            context.px(80),
            context.px(40),
          ),
          child: ValueListenableBuilder<List<Camera>>(
            valueListenable: store.listenable,
            builder: (context, cameras, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Камери',
                  style: TextStyle(
                    fontSize: context.sp(38),
                    fontWeight: FontWeight.w500,
                    color: Nocturne.text,
                  ),
                ),
                SizedBox(height: context.px(24)),
                Expanded(
                  child: cameras.isEmpty
                      ? const EmptyView(
                          message:
                              'Ще жодної камери. Додайте адресу RTSP — '
                              'вона є в налаштуваннях самої камери',
                        )
                      : GridView.builder(
                          clipBehavior: Clip.none,
                          gridDelegate:
                              SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: context.px(420),
                                childAspectRatio: 16 / 7,
                                crossAxisSpacing: context.px(18),
                                mainAxisSpacing: context.px(18),
                              ),
                          itemCount: cameras.length,
                          itemBuilder: (context, index) => _CameraTile(
                            camera: cameras[index],
                            autofocus: index == 0,
                          ),
                        ),
                ),
                SizedBox(height: context.px(18)),
                TvChipRow(
                  itemCount: 1,
                  builder: (context, index) => TvChip(
                    label: 'Додати камеру',
                    autofocus: cameras.isEmpty,
                    onSelect: () => addCamera(context),
                  ),
                ),
                SizedBox(height: context.px(14)),
                Text(
                  'OK дивитись  ·  ⏯ прибрати  ·  ⌫ назад',
                  style: TextStyle(
                    fontSize: context.sp(14),
                    color: Nocturne.neutral700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for a name and an address, in that order.
///
/// Shared with settings, where the first camera is added — the tab only
/// appears once there is one, so there has to be a way in from somewhere else.
Future<void> addCamera(BuildContext context) async {
  final store = context.read<CameraStore>();

  final name = await NameEntryScreen.show(
    context,
    title: 'Назва камери',
    confirmLabel: 'Далі',
  );
  if (name == null || name.trim().isEmpty || !context.mounted) return;

  final url = await NameEntryScreen.show(
    context,
    title: 'Адреса RTSP',
    initial: 'rtsp://',
    confirmLabel: 'Додати',
    // Letters, digits and the punctuation an address is made of. A hostname
    // cannot contain Cyrillic, so that keyboard would only be in the way.
    layout: KeyboardLayout.address,
  );
  if (url == null || url.trim().length < 8) return;

  await store.add(Camera(name: name.trim(), url: url.trim()));
}

class _CameraTile extends StatefulWidget {
  const _CameraTile({required this.camera, required this.autofocus});

  final Camera camera;
  final bool autofocus;

  @override
  State<_CameraTile> createState() => _CameraTileState();
}

class _CameraTileState extends State<_CameraTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final camera = widget.camera;

    return Focusable(
      autofocus: widget.autofocus,
      scaleOnFocus: 1.03,
      onSelect: () =>
          Navigator.of(context).push(CameraPlayerScreen.route(camera)),
      onSecondary: () => context.read<CameraStore>().remove(camera),
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) revealOnFocus(context, alignment: 0.3);
      },
      child: Container(
        padding: EdgeInsets.all(context.px(18)),
        decoration: BoxDecoration(
          color: _focused ? context.accentTint : context.surface,
          borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.videocam_outlined,
              size: context.px(30),
              color: _focused ? context.accent : Nocturne.neutral500,
            ),
            SizedBox(width: context.px(16)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    camera.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(21),
                      color: Nocturne.text,
                    ),
                  ),
                  SizedBox(height: context.px(4)),
                  Text(
                    // The password is hidden: this is on a television other
                    // people are in the room with.
                    camera.safeUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(14),
                      color: Nocturne.neutral600,
                    ),
                  ),
                  if (!camera.isRtsp) ...[
                    SizedBox(height: context.px(4)),
                    Text(
                      'не RTSP — приставка це не програє',
                      style: TextStyle(
                        fontSize: context.sp(13),
                        color: context.accentSoft,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
