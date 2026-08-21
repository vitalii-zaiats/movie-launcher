import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../widgets/poster_card.dart';
import '../../../widgets/status_views.dart';
import '../../details/view/details_page.dart';
import '../cubit/catalog_cubit.dart';
import '../cubit/catalog_state.dart';
import '../widgets/filter_bar.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  /// Starts the next page while roughly two rows are still below the fold, so
  /// the grid rarely shows the loading footer.
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 600) {
      context.read<CatalogCubit>().loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CatalogCubit>();

    return BlocBuilder<CatalogCubit, CatalogState>(
      builder: (context, state) {
        return Column(
          children: [
            FilterBar(
              type: state.type,
              filters: state.sectionFilters,
              genreSlug: state.genreSlug,
              yearSlug: state.yearSlug,
              onTypeChanged: cubit.changeType,
              onGenreChanged: cubit.setGenre,
              onYearChanged: cubit.setYear,
              onClear: cubit.clearFilters,
            ),
            Expanded(
              child: _Body(state: state, controller: _scrollController),
            ),
          ],
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state, required this.controller});

  final CatalogState state;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CatalogCubit>();

    if (state.status.isFailure) {
      return ErrorView(
        message: state.error ?? 'Не вдалося завантажити каталог',
        onRetry: cubit.retry,
      );
    }
    if (state.status.isLoading && state.items.isEmpty) {
      return const LoadingView();
    }
    if (state.status.isSuccess && state.items.isEmpty) {
      return const EmptyView(message: 'За цими фільтрами нічого не знайшлось');
    }

    return RefreshIndicator(
      onRefresh: cubit.refresh,
      child: CustomScrollView(
        controller: controller,
        slivers: [
          if (state.meta != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(
                  '${state.meta!.total} тайтлів',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 160,
                childAspectRatio: 0.52,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final card = state.items[index];
                return PosterCard(
                  card: card,
                  onTap: () =>
                      Navigator.of(context).push(DetailsPage.route(card.slug)),
                );
              }, childCount: state.items.length),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 72,
              child: Center(
                child: state.isLoadingMore
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : state.canLoadMore
                    ? TextButton(
                        onPressed: cubit.loadMore,
                        child: const Text('Завантажити ще'),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
