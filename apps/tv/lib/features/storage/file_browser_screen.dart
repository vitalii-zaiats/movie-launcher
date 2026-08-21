import 'package:flutter/material.dart';

import '../../core/labels.dart';
import '../../platform/box.dart';
import '../../platform/box_for_platform.dart';
import '../../theme/nocturne.dart';
import '../../widgets/focusable.dart';
import '../../widgets/status_views.dart';
import 'local_player_screen.dart';

/// What is actually on a drive.
///
/// One directory at a time, with its own stack: BACK walks up until the drive's
/// root and only then leaves the screen. Above the root there is nothing worth
/// showing — the system's own directories are not something to wander into with
/// a remote.
class FileBrowserScreen extends StatefulWidget {
  const FileBrowserScreen({required this.label, required this.root, super.key});

  /// What the drive is called, for the header.
  final String label;

  final String root;

  static Route<void> route({required String label, required String root}) =>
      MaterialPageRoute<void>(
        builder: (_) => FileBrowserScreen(label: label, root: root),
      );

  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen> {
  final _box = platformBox;

  late final List<String> _stack = [widget.root];

  Future<List<BoxFile>>? _entries;
  bool? _allowed;

  String get _path => _stack.last;

  @override
  void initState() {
    super.initState();
    _check();
  }

  /// Reading a drive needs the owner's say-so, and on Android 11 and up that
  /// is a settings screen rather than a dialog — so this is re-checked on
  /// every return rather than asked once.
  Future<void> _check() async {
    final allowed = await _box.canReadFiles();
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _entries = allowed ? _box.listDir(_path) : null;
    });
  }

  void _reload() => setState(() => _entries = _box.listDir(_path));

  void _enter(BoxFile entry) {
    setState(() {
      _stack.add(entry.path);
      _entries = _box.listDir(entry.path);
    });
  }

  /// Up one directory. `false` when there is nowhere left to go, which is when
  /// BACK should leave the screen instead.
  bool _up() {
    if (_stack.length < 2) return false;
    setState(() {
      _stack.removeLast();
      _entries = _box.listDir(_path);
    });
    return true;
  }

  Future<void> _open(BoxFile file) async {
    if (file.isPlayable) {
      await Navigator.of(context).push(LocalPlayerScreen.route(file));
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final opened = await _box.openFile(file.path);
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('На приставці немає нічого, що відкриє цей файл'),
        ),
      );
    }
  }

  /// `Внутрішня пам'ять / Movies / 2024`
  String get _crumbs {
    final parts = [
      widget.label,
      for (final path in _stack.skip(1)) path.split('/').last,
    ];
    return parts.join('  ›  ');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // BACK walks the stack first; only an empty one leaves.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!_up()) Navigator.of(context).pop();
      },
      child: Scaffold(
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
                  _crumbs,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.sp(30),
                    fontWeight: FontWeight.w500,
                    color: Nocturne.text,
                  ),
                ),
                SizedBox(height: context.px(24)),
                Expanded(child: _body()),
                Text(
                  'OK відкрити  ·  ⌫ вгору',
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

  Widget _body() {
    if (_allowed == null) return const LoadingView();
    if (_allowed == false) return _Permission(onDone: _check);

    return FutureBuilder<List<BoxFile>>(
      future: _entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LoadingView();
        }
        if (snapshot.hasError) {
          return ErrorView(
            message: 'Не вдалося прочитати теку',
            onRetry: _reload,
          );
        }

        final entries = snapshot.data ?? const <BoxFile>[];
        if (entries.isEmpty) return const EmptyView(message: 'Тут порожньо');

        return ListView.separated(
          clipBehavior: Clip.none,
          itemCount: entries.length,
          separatorBuilder: (_, _) => SizedBox(height: context.px(6)),
          itemBuilder: (context, index) => _Row(
            file: entries[index],
            autofocus: index == 0,
            onSelect: () => entries[index].isDirectory
                ? _enter(entries[index])
                : _open(entries[index]),
          ),
        );
      },
    );
  }
}

/// The wall between here and the drives, and the one way through it.
class _Permission extends StatelessWidget {
  const _Permission({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Потрібен доступ до файлів',
          style: TextStyle(
            fontSize: context.sp(26),
            fontWeight: FontWeight.w500,
            color: Nocturne.text,
          ),
        ),
        SizedBox(height: context.px(12)),
        SizedBox(
          width: context.px(900),
          child: Text(
            'Android відкриє свій екран дозволів. Увімкніть там доступ до '
            'файлів для Kinostrain і поверніться сюди.',
            style: TextStyle(
              fontSize: context.sp(18),
              height: 1.5,
              color: Nocturne.neutral500,
            ),
          ),
        ),
        SizedBox(height: context.px(26)),
        Row(
          children: [
            _Button(
              label: 'Відкрити дозволи',
              icon: Icons.lock_open,
              autofocus: true,
              onSelect: () async {
                await platformBox.requestReadFiles();
                onDone();
              },
            ),
            SizedBox(width: context.px(16)),
            _Button(
              label: 'Перевірити ще раз',
              icon: Icons.refresh,
              onSelect: onDone,
            ),
          ],
        ),
      ],
    );
  }
}

class _Button extends StatefulWidget {
  const _Button({
    required this.label,
    required this.icon,
    required this.onSelect,
    this.autofocus = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelect;
  final bool autofocus;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focusable(
      autofocus: widget.autofocus,
      scaleOnFocus: 1.04,
      onSelect: widget.onSelect,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.px(26),
          vertical: context.px(14),
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: _focused ? context.accent : Nocturne.neutral700,
            width: context.px(1),
          ),
          borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icon, size: context.px(20), color: Nocturne.text),
            SizedBox(width: context.px(10)),
            Text(
              widget.label,
              style: TextStyle(fontSize: context.sp(18), color: Nocturne.text),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    required this.file,
    required this.autofocus,
    required this.onSelect,
  });

  final BoxFile file;
  final bool autofocus;
  final VoidCallback onSelect;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final file = widget.file;

    return Focusable(
      autofocus: widget.autofocus,
      scaleOnFocus: 1.01,
      onSelect: widget.onSelect,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) revealOnFocus(context, alignment: 0.3);
      },
      child: Container(
        color: _focused ? context.surface : Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: context.px(16),
          vertical: context.px(12),
        ),
        child: Row(
          children: [
            Icon(
              _glyph(file),
              size: context.px(24),
              color: file.isDirectory ? context.accent : Nocturne.neutral500,
            ),
            SizedBox(width: context.px(18)),
            Expanded(
              child: Text(
                file.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(19),
                  color: Nocturne.text,
                ),
              ),
            ),
            if (!file.isDirectory) ...[
              Text(
                byteSize(file.bytes),
                style: TextStyle(
                  fontSize: context.sp(16),
                  color: Nocturne.neutral600,
                ),
              ),
              SizedBox(width: context.px(28)),
            ],
            Text(
              _day(file.modified),
              style: TextStyle(
                fontSize: context.sp(16),
                color: Nocturne.neutral700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _glyph(BoxFile file) {
  if (file.isDirectory) return Icons.folder_rounded;
  if (file.isVideo) return Icons.movie_outlined;
  if (file.isPlayable) return Icons.music_note_outlined;
  if (file.isApk) return Icons.android;
  return switch (file.extension) {
    'jpg' || 'jpeg' || 'png' || 'webp' || 'gif' => Icons.image_outlined,
    'pdf' || 'txt' || 'md' || 'srt' => Icons.description_outlined,
    'zip' || 'rar' || '7z' || 'tar' || 'gz' => Icons.folder_zip_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

/// `2026-08-21`. Sortable at a glance and no month names to translate.
String _day(DateTime at) =>
    '${at.year}-${at.month.toString().padLeft(2, '0')}-'
    '${at.day.toString().padLeft(2, '0')}';
