import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/labels.dart';
import '../../../widgets/status_views.dart';
import '../../details/view/details_page.dart';
import '../cubit/home_cubit.dart';
import '../cubit/home_state.dart';
import '../widgets/hero_slider.dart';
import '../widgets/poster_rail.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) {
        if (state.status.isFailure) {
          return ErrorView(
            message: state.error ?? 'Не вдалося завантажити',
            onRetry: context.read<HomeCubit>().refresh,
          );
        }
        if (!state.status.isSuccess) return const LoadingView();

        return RefreshIndicator(
          onRefresh: context.read<HomeCubit>().refresh,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: HeroSlider(
                  items: state.slider,
                  onOpen: (card) => _open(context, card),
                ),
              ),
              SliverToBoxAdapter(
                child: _SectionTabs(
                  selected: state.type,
                  onSelected: (type) =>
                      context.read<HomeCubit>().load(type: type),
                ),
              ),
              const SliverToBoxAdapter(child: SectionHeader(title: 'У тренді')),
              SliverToBoxAdapter(
                child: PosterRail(
                  items: state.trending,
                  onOpen: (card) => _open(context, card),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  void _open(BuildContext context, ContentCard card) {
    Navigator.of(context).push(DetailsPage.route(card.slug));
  }
}

/// Scopes the whole home screen to one section, or to everything.
class _SectionTabs extends StatelessWidget {
  const _SectionTabs({required this.selected, required this.onSelected});

  final ContentType? selected;
  final ValueChanged<ContentType?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          ChoiceChip(
            label: const Text('Усе'),
            selected: selected == null,
            onSelected: (_) => onSelected(null),
          ),
          for (final type in ContentType.values) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(contentTypeLabel(type)),
              selected: selected == type,
              onSelected: (_) => onSelected(type),
            ),
          ],
        ],
      ),
    );
  }
}
