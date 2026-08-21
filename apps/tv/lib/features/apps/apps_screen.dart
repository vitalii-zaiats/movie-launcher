import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/pinned_apps_store.dart';
import '../../platform/box.dart';
import '../../platform/box_for_platform.dart';
import '../../theme/nocturne.dart';
import '../../widgets/focusable.dart';
import '../../widgets/status_views.dart';
import '../fdroid/fdroid_screen.dart';

/// Everything else installed on the box.
///
/// A launcher that only played films would strand whatever the owner sideloaded
/// onto the box, so this is the way back out to it.
class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const AppsScreen());

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  final _box = platformBox;

  late Future<List<InstalledApp>> _apps = _box.apps();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.px(80),
            context.px(48),
            context.px(80),
            context.px(40),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Застосунки',
                style: TextStyle(
                  fontSize: context.sp(38),
                  fontWeight: FontWeight.w500,
                  color: Nocturne.text,
                ),
              ),
              SizedBox(height: context.px(28)),
              Expanded(
                child: FutureBuilder<List<InstalledApp>>(
                  future: _apps,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const LoadingView();
                    }
                    if (snapshot.hasError) {
                      return ErrorView(
                        message: 'Не вдалося прочитати список застосунків',
                        onRetry: () => setState(() => _apps = _box.apps()),
                      );
                    }
                    final apps = snapshot.data ?? const <InstalledApp>[];
                    if (apps.isEmpty) {
                      return const EmptyView(
                        message: 'На цьому боксі більше нічого не встановлено',
                      );
                    }
                    return GridView.builder(
                      clipBehavior: Clip.none,
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: context.px(320),
                        childAspectRatio: 16 / 10,
                        crossAxisSpacing: context.px(20),
                        mainAxisSpacing: context.px(20),
                      ),
                      itemCount: apps.length,
                      itemBuilder: (context, index) =>
                          _AppTile(app: apps[index], autofocus: index == 0),
                    );
                  },
                ),
              ),
              _Actions(box: _box),
              SizedBox(height: context.px(14)),
              Text(
                'OK відкрити  ·  ⏯ закріпити на головній  ·  ⌫ назад',
                style: TextStyle(
                  fontSize: context.sp(14),
                  color: Nocturne.neutral700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({required this.app, required this.autofocus});

  final InstalledApp app;
  final bool autofocus;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  final _box = platformBox;

  Uint8List? _art;
  bool _banner = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _loadArt();
  }

  Future<void> _loadArt() async {
    final art = await _box.art(widget.app.package);
    if (!mounted || art == null) return;
    setState(() {
      _art = art.bytes;
      _banner = art.banner;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pinned = context.read<PinnedAppsStore>();

    return Focusable(
      autofocus: widget.autofocus,
      onSelect: () => _box.launch(widget.app.package),
      // Pin or unpin. The rail it feeds is on the home screen, which is the
      // whole point — nobody should walk to this tab to open YouTube.
      onSecondary: () async {
        final messenger = ScaffoldMessenger.of(context);
        final room = await pinned.toggle(widget.app.package);
        if (!room) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'На головній уже ${PinnedAppsStore.max} застосунки — '
                'відкріпіть щось',
              ),
            ),
          );
        }
      },
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) revealOnFocus(context, alignment: 0.3);
      },
      child: Container(
        color: context.surface,
        child: _art == null
            ? const SizedBox.shrink()
            // A banner is drawn to be a tile and fills it; an icon keeps its
            // own proportions, because an icon stretched to 16:9 is a blurry
            // square.
            : _banner
            ? Image.memory(_art!, fit: BoxFit.cover)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.memory(_art!, height: context.px(72)),
                  SizedBox(height: context.px(12)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: context.px(12)),
                    child: Text(
                      widget.app.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.sp(16),
                        color: _focused ? Nocturne.text : Nocturne.neutral400,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The two ways out of this screen that are not an installed app: get another
/// one, or go to the settings that own the box itself.
class _Actions extends StatelessWidget {
  const _Actions({required this.box});

  final Box box;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: context.px(24)),
      child: Row(
        children: [
          _Action(
            icon: Icons.download_outlined,
            label: 'Встановити з F-Droid',
            onSelect: () => Navigator.of(context).push(FdroidScreen.route()),
          ),
          SizedBox(width: context.px(16)),
          _Action(
            icon: Icons.settings_outlined,
            label: 'Налаштування боксу',
            onSelect: box.settings,
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onSelect,
  });

  final IconData icon;
  final String label;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return Focusable(
      scaleOnFocus: 1.02,
      onSelect: onSelect,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.px(24),
          vertical: context.px(14),
        ),
        decoration: BoxDecoration(
          border: Border.all(color: Nocturne.neutral800, width: context.px(1)),
          borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: context.px(20), color: Nocturne.neutral400),
            SizedBox(width: context.px(10)),
            Text(
              label,
              style: TextStyle(
                fontSize: context.sp(17),
                color: Nocturne.neutral300,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
