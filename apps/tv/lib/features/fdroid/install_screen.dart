import 'package:fdroid/fdroid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/apk_downloader.dart';
import '../../theme/nocturne.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/status_views.dart';
import '../home/widgets/hero_panel.dart' show HeroButton;
import 'install_cubit.dart';

/// One app from the catalogue, and the way to put it on the box.
class InstallScreen extends StatelessWidget {
  const InstallScreen({super.key});

  static Route<void> route(FdroidApp app) => MaterialPageRoute<void>(
    builder: (context) => BlocProvider(
      create: (context) => InstallCubit(
        context.read<FdroidClient>(),
        context.read<ApkDownloader>(),
        app,
      )..look(),
      child: const InstallScreen(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = context.read<InstallCubit>().app;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.px(80),
            context.px(56),
            context.px(80),
            context.px(40),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(app: app),
              SizedBox(height: context.px(36)),
              const Expanded(child: _Body()),
              Text(
                'Встановлення підтверджує система, не лаунчер  ·  ⌫ назад',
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

class _Header extends StatelessWidget {
  const _Header({required this.app});

  final FdroidApp app;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: context.px(96),
          height: context.px(96),
          child: PosterImage(
            url: app.iconUrl,
            fit: BoxFit.contain,
            placeholderIcon: Icons.android,
          ),
        ),
        SizedBox(width: context.px(24)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                app.name,
                style: TextStyle(
                  fontSize: context.sp(38),
                  fontWeight: FontWeight.w500,
                  color: Nocturne.text,
                ),
              ),
              SizedBox(height: context.px(6)),
              Text(
                app.packageName,
                style: TextStyle(
                  fontSize: context.sp(15),
                  color: Nocturne.neutral600,
                ),
              ),
              if (app.summary.isNotEmpty) ...[
                SizedBox(height: context.px(12)),
                Text(
                  app.summary,
                  style: TextStyle(
                    fontSize: context.sp(18),
                    color: Nocturne.neutral400,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (app.license != null)
          Text(
            app.license!,
            style: TextStyle(
              fontSize: context.sp(14),
              color: Nocturne.neutral700,
            ),
          ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<InstallCubit>();

    return BlocBuilder<InstallCubit, InstallState>(
      builder: (context, state) => switch (state.phase) {
        InstallPhase.looking => const LoadingView(),
        InstallPhase.failed => ErrorView(
          message: state.error ?? 'Каталог не відповів',
          onRetry: cubit.look,
        ),
        InstallPhase.unsupported => EmptyView(
          message: state.error ?? 'Ця приставка не запустить жодну зі збірок',
        ),
        InstallPhase.downloading => const _Downloading(),
        InstallPhase.handedOver => const _HandedOver(),
        InstallPhase.ready => const _Ready(),
      },
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<InstallCubit>();
    final state = context.watch<InstallCubit>().state;
    final release = state.release!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Facts(release: release),
        if (state.error != null) ...[
          SizedBox(height: context.px(20)),
          Text(
            state.error!,
            style: TextStyle(
              fontSize: context.sp(17),
              color: context.accentSoft,
            ),
          ),
        ],
        if (state.needsPermission) ...[
          SizedBox(height: context.px(24)),
          Text(
            'Спершу дозвольте лаунчеру встановлювати застосунки — '
            'Android питає про це один раз.',
            style: TextStyle(
              fontSize: context.sp(17),
              color: Nocturne.neutral400,
            ),
          ),
        ],
        SizedBox(height: context.px(28)),
        Row(
          children: [
            if (state.needsPermission)
              HeroButton(
                label: 'Дозволити встановлення',
                icon: Icons.lock_open,
                primary: true,
                autofocus: true,
                onSelect: cubit.grantPermission,
              )
            else
              HeroButton(
                label: 'Встановити',
                icon: Icons.download,
                primary: true,
                autofocus: true,
                onSelect: cubit.download,
              ),
            SizedBox(width: context.px(16)),
            HeroButton(
              label: 'Назад',
              icon: Icons.arrow_back,
              onSelect: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}

class _Downloading extends StatelessWidget {
  const _Downloading();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<InstallCubit>();
    final state = context.watch<InstallCubit>().state;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Facts(release: state.release!),
        SizedBox(height: context.px(28)),
        Text(
          state.total == null
              ? 'Завантажено ${_mib(state.received)}'
              : '${_mib(state.received)} з ${_mib(state.total!)}',
          style: TextStyle(fontSize: context.sp(20), color: Nocturne.text),
        ),
        SizedBox(height: context.px(12)),
        // Indeterminate when the mirror did not say how much is coming, which
        // some of them do not.
        SizedBox(
          width: context.px(620),
          height: context.px(6),
          child: state.fraction == null
              ? const LinearProgressIndicator()
              : LinearProgressIndicator(
                  value: state.fraction,
                  backgroundColor: Nocturne.neutral900,
                ),
        ),
        SizedBox(height: context.px(28)),
        HeroButton(
          label: 'Скасувати',
          icon: Icons.close,
          autofocus: true,
          onSelect: cubit.cancel,
        ),
      ],
    );
  }
}

class _HandedOver extends StatelessWidget {
  const _HandedOver();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Файл передано системі',
          style: TextStyle(
            fontSize: context.sp(26),
            fontWeight: FontWeight.w500,
            color: Nocturne.text,
          ),
        ),
        SizedBox(height: context.px(12)),
        Text(
          'Android запитає підтвердження. Якщо вікно не зʼявилося — воно вже '
          'позаду цього екрана.',
          style: TextStyle(
            fontSize: context.sp(18),
            color: Nocturne.neutral400,
            height: 1.4,
          ),
        ),
        SizedBox(height: context.px(28)),
        HeroButton(
          label: 'Готово',
          icon: Icons.check,
          primary: true,
          autofocus: true,
          onSelect: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// What the chosen build is, in the four lines that decide whether to take it.
class _Facts extends StatelessWidget {
  const _Facts({required this.release});

  final FdroidRelease release;

  @override
  Widget build(BuildContext context) {
    final facts = <(String, String)>[
      ('ВЕРСІЯ', release.versionName),
      if (release.sizeLabel != null) ('РОЗМІР', release.sizeLabel!),
      (
        'АРХІТЕКТУРА',
        release.isUniversal ? 'будь-яка' : release.abis.join(', '),
      ),
      if (release.minAndroid != null) ('ANDROID', 'від ${release.minAndroid}'),
    ];

    return Row(
      children: [
        for (final (label, value) in facts)
          Padding(
            padding: EdgeInsets.only(right: context.px(56)),
            child: Column(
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
                SizedBox(height: context.px(6)),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: context.sp(20),
                    color: Nocturne.text,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String _mib(int bytes) => '${(bytes / 1024 / 1024).toStringAsFixed(1)} МіБ';
