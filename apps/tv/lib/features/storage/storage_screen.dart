import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/labels.dart';
import '../../data/ftp_service.dart';
import '../../platform/box.dart';
import '../../platform/box_for_platform.dart';
import '../../theme/nocturne.dart';
import '../../widgets/chip_row.dart';
import '../../widgets/focusable.dart';
import '../../widgets/status_views.dart';
import 'file_browser_screen.dart';

/// What is on the box, how much room is left, and what is actually on it.
///
/// Each drive opens into a browser. Sending files *to* the box is still
/// scaffolded and deliberately inert — the transport has not been chosen, and a
/// button that looks like it works and does not is worse than one that says
/// so.
class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const StorageScreen());

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  final _box = platformBox;

  late Future<List<StorageVolume>> _volumes = _box.storage();

  void _reload() => setState(() => _volumes = _box.storage());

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
                'Сховище',
                style: TextStyle(
                  fontSize: context.sp(38),
                  fontWeight: FontWeight.w500,
                  color: Nocturne.text,
                ),
              ),
              SizedBox(height: context.px(28)),

              Expanded(
                child: FutureBuilder<List<StorageVolume>>(
                  future: _volumes,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const LoadingView();
                    }
                    if (snapshot.hasError) {
                      return ErrorView(
                        message: 'Не вдалося прочитати сховище',
                        onRetry: _reload,
                      );
                    }

                    final volumes = snapshot.data ?? const <StorageVolume>[];
                    if (volumes.isEmpty) {
                      return const EmptyView(
                        message: 'Бокс не повідомив про жодний носій',
                      );
                    }

                    return ListView(
                      clipBehavior: Clip.none,
                      children: [
                        for (final volume in volumes)
                          _VolumeCard(volume: volume, onRefresh: _reload),
                        SizedBox(height: context.px(28)),
                        _SendFile(
                          root: volumes.isEmpty ? null : volumes.first.root,
                        ),
                      ],
                    );
                  },
                ),
              ),

              Text(
                'OK відкрити носій  ·  ⌫ назад',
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

class _VolumeCard extends StatelessWidget {
  const _VolumeCard({required this.volume, required this.onRefresh});

  final StorageVolume volume;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: context.px(14)),
      child: Focusable(
        scaleOnFocus: 1.01,
        // The card *is* the way in. A bar showing how full a drive is, with no
        // way to look at what filled it, only raises the question.
        onSelect: () => Navigator.of(
          context,
        ).push(FileBrowserScreen.route(label: volume.label, root: volume.root)),
        child: _card(context),
      ),
    );
  }

  Widget _card(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.px(24)),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                volume.removable
                    ? Icons.sd_card_outlined
                    : Icons.storage_rounded,
                size: context.px(24),
                color: Nocturne.neutral500,
              ),
              SizedBox(width: context.px(14)),
              Expanded(
                child: Text(
                  volume.label,
                  style: TextStyle(
                    fontSize: context.sp(23),
                    color: Nocturne.text,
                  ),
                ),
              ),
              Text(
                '${(volume.usedFraction * 100).round()}%',
                style: TextStyle(
                  fontSize: context.sp(18),
                  color: volume.isNearlyFull
                      ? context.accentSoft
                      : Nocturne.neutral500,
                ),
              ),
            ],
          ),
          SizedBox(height: context.px(16)),

          // Used against total, as one bar. Two numbers under it, because a
          // bar alone never says how much is actually left.
          ClipRRect(
            borderRadius: BorderRadius.circular(context.px(3)),
            child: Stack(
              children: [
                Container(height: context.px(6), color: Nocturne.neutral900),
                FractionallySizedBox(
                  widthFactor: volume.usedFraction,
                  child: Container(
                    height: context.px(6),
                    color: volume.isNearlyFull
                        ? context.accentSoft
                        : context.accent,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: context.px(12)),

          Row(
            children: [
              Text(
                'Зайнято ${byteSize(volume.usedBytes)}',
                style: TextStyle(
                  fontSize: context.sp(17),
                  color: Nocturne.neutral400,
                ),
              ),
              const Spacer(),
              Text(
                'Вільно ${byteSize(volume.freeBytes)} з '
                '${byteSize(volume.totalBytes)}',
                style: TextStyle(
                  fontSize: context.sp(17),
                  color: Nocturne.neutral500,
                ),
              ),
            ],
          ),

          if (volume.isNearlyFull) ...[
            SizedBox(height: context.px(10)),
            Text(
              'Місця майже немає — завантаженню не буде куди лягти.',
              style: TextStyle(
                fontSize: context.sp(16),
                color: context.accentSoft,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// How files get onto the box: an FTP server, on for as long as it takes.
///
/// FTP because of what is on the other end — every desktop file manager opens
/// `ftp://` already, and a phone is one free app away. Nothing has to be
/// installed on the sending side, and nothing goes through anybody's server.
///
/// Off by default and the password changes every time it starts. While it is
/// on, anybody on this network who has the password can write to the box's
/// storage, and the screen says so rather than burying it.
class _SendFile extends StatefulWidget {
  const _SendFile({required this.root});

  /// The drive being shared — the same one the browser shows, so a file that
  /// arrives is a file you can then find.
  final String? root;

  @override
  State<_SendFile> createState() => _SendFileState();
}

class _SendFileState extends State<_SendFile> {
  final _ftp = FtpService();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    unawaited(_ftp.stop());
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    if (_ftp.isRunning) {
      await _ftp.stop();
    } else {
      final root = widget.root;
      if (root == null) {
        setState(() {
          _busy = false;
          _error = 'Немає носія, на який класти файли';
        });
        return;
      }

      final address = await _ftp.start(Directory(root));
      if (address == null && mounted) {
        setState(() {
          _busy = false;
          _error =
              'Не вдалося відкрити порт — можливо, він уже зайнятий, '
              'або приставка не в мережі';
        });
        return;
      }
    }

    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final address = _ftp.address;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TvChipRowLabel(text: 'НАДІСЛАТИ ФАЙЛ'),
        SizedBox(height: context.px(8)),
        SizedBox(
          width: context.px(1000),
          child: Text(
            address == null
                ? 'Увімкніть — і приставка почне приймати файли по FTP. '
                      'Відкрийте адресу у провіднику на компʼютері або в '
                      'будь-якому FTP-клієнті на телефоні.'
                : 'Поки це увімкнено, будь-хто в цій мережі з паролем може '
                      'писати на приставку. Вимкніть, коли передасте.',
            style: TextStyle(
              fontSize: context.sp(17),
              height: 1.5,
              color: Nocturne.neutral600,
            ),
          ),
        ),
        SizedBox(height: context.px(14)),
        if (address != null) ...[
          _Address(address: address),
          SizedBox(height: context.px(16)),
        ],
        if (_error != null) ...[
          SizedBox(
            width: context.px(1000),
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: context.sp(17),
                height: 1.4,
                color: context.accentSoft,
              ),
            ),
          ),
          SizedBox(height: context.px(14)),
        ],
        TvChipRow(
          itemCount: 1,
          builder: (context, index) => TvChip(
            label: _ftp.isRunning ? 'Вимкнути' : 'Приймати файли',
            hint: _busy ? 'зачекайте' : null,
            selected: _ftp.isRunning,
            onSelect: _toggle,
          ),
        ),
      ],
    );
  }
}

/// The three things somebody has to copy into a client.
class _Address extends StatelessWidget {
  const _Address({required this.address});

  final FtpAddress address;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.px(24)),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
      ),
      child: Row(
        children: [
          _Fact(label: 'АДРЕСА', value: address.url, wide: true),
          SizedBox(width: context.px(56)),
          _Fact(label: 'КОРИСТУВАЧ', value: address.username),
          SizedBox(width: context.px(56)),
          _Fact(label: 'ПАРОЛЬ', value: address.password, accent: true),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    this.wide = false,
    this.accent = false,
  });

  final String label;
  final String value;
  final bool wide;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: context.sp(12),
            letterSpacing: context.px(2),
            color: Nocturne.neutral700,
          ),
        ),
        SizedBox(height: context.px(8)),
        Text(
          value,
          style: TextStyle(
            fontSize: context.sp(wide ? 30 : 26),
            color: accent ? context.accent : Nocturne.text,
          ),
        ),
      ],
    );
  }
}
