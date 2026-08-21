import 'package:fdroid/fdroid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../theme/nocturne.dart';
import '../../widgets/dpad_keyboard.dart';
import '../../widgets/focusable.dart';
import '../../widgets/hardware_typing.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/status_views.dart';
import 'fdroid_cubit.dart';
import 'install_screen.dart';

/// Finding something to install, from a remote.
///
/// Keyboard on the left and results on the right, the same way film search
/// works — there is one way to type on this box and no reason for a second.
class FdroidScreen extends StatelessWidget {
  const FdroidScreen({super.key});

  static Route<void> route() => MaterialPageRoute<void>(
    builder: (context) => BlocProvider(
      create: (context) => FdroidSearchCubit(context.read<FdroidClient>()),
      child: const FdroidScreen(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FdroidSearchCubit>();

    return HardwareTyping(
      onCharacter: cubit.type,
      onBackspace: cubit.backspace,
      onClear: cubit.clear,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              context.px(80),
              context.px(48),
              context.px(80),
              context.px(40),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: context.px(700),
                  child: SingleChildScrollView(
                    clipBehavior: Clip.none,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _QueryLine(),
                        SizedBox(height: context.px(28)),
                        DpadKeyboard(
                          onKey: cubit.type,
                          onBackspace: cubit.backspace,
                          onClear: cubit.clear,
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: context.px(60)),
                const Expanded(child: _Results()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QueryLine extends StatelessWidget {
  const _QueryLine();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FdroidSearchCubit, FdroidSearchState>(
      buildWhen: (previous, current) => previous.query != current.query,
      builder: (context, state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'F-DROID',
            style: TextStyle(
              fontSize: context.sp(13),
              letterSpacing: context.px(3),
              color: context.accent,
            ),
          ),
          SizedBox(height: context.px(10)),
          Text(
            state.query.isEmpty ? 'Назва застосунку' : state.query,
            style: TextStyle(
              fontSize: context.sp(40),
              fontWeight: FontWeight.w500,
              color: state.query.isEmpty ? Nocturne.neutral700 : Nocturne.text,
            ),
          ),
          SizedBox(height: context.px(10)),
          Container(
            height: context.px(1),
            width: context.px(640),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  Nocturne.divider,
                  Nocturne.divider,
                  Colors.transparent,
                ],
                stops: const [0, 0.08, 0.92, 1],
              ),
            ),
          ),
          SizedBox(height: context.px(12)),
          Text(
            'Каталог вільних застосунків. Встановлення підтверджує система.',
            style: TextStyle(
              fontSize: context.sp(14),
              color: Nocturne.neutral700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FdroidSearchCubit, FdroidSearchState>(
      builder: (context, state) {
        if (state.status.isFailure) {
          return ErrorView(message: state.error ?? 'Каталог не відповів');
        }
        if (state.isTooShort) {
          return const EmptyView(message: 'Введіть принаймні дві літери');
        }
        if (state.status.isLoading && state.results.isEmpty) {
          return const LoadingView();
        }
        if (state.results.isEmpty) {
          return const EmptyView(message: 'Нічого не знайшлося');
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${state.results.length} застосунків',
              style: TextStyle(
                fontSize: context.sp(15),
                color: Nocturne.neutral600,
              ),
            ),
            SizedBox(height: context.px(16)),
            Expanded(
              child: ListView.separated(
                clipBehavior: Clip.none,
                itemCount: state.results.length,
                separatorBuilder: (_, _) => SizedBox(height: context.px(10)),
                itemBuilder: (context, index) =>
                    _AppRow(app: state.results[index]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AppRow extends StatefulWidget {
  const _AppRow({required this.app});

  final FdroidApp app;

  @override
  State<_AppRow> createState() => _AppRowState();
}

class _AppRowState extends State<_AppRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;

    return Focusable(
      scaleOnFocus: 1.01,
      onSelect: () => Navigator.of(context).push(InstallScreen.route(app)),
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) revealOnFocus(context, alignment: 0.3);
      },
      child: Container(
        color: _focused ? context.surface : Colors.transparent,
        padding: EdgeInsets.all(context.px(10)),
        child: Row(
          children: [
            SizedBox(
              width: context.px(56),
              height: context.px(56),
              child: PosterImage(
                url: app.iconUrl,
                fit: BoxFit.contain,
                placeholderIcon: Icons.android,
              ),
            ),
            SizedBox(width: context.px(16)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    app.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(20),
                      color: Nocturne.text,
                    ),
                  ),
                  if (app.summary.isNotEmpty) ...[
                    SizedBox(height: context.px(4)),
                    Text(
                      app.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.sp(15),
                        color: Nocturne.neutral500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (app.license != null) ...[
              SizedBox(width: context.px(12)),
              Text(
                app.license!,
                style: TextStyle(
                  fontSize: context.sp(13),
                  color: Nocturne.neutral700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
