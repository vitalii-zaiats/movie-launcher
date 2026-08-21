import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/labels.dart';
import '../../../widgets/poster_image.dart';
import '../../../widgets/status_views.dart';
import '../cubit/details_cubit.dart';
import '../cubit/details_state.dart';
import '../widgets/cast_rail.dart';
import '../widgets/franchise_rail.dart';
import '../widgets/watch_sheet.dart';

class DetailsPage extends StatelessWidget {
  const DetailsPage({super.key});

  /// Route that builds its own cubit and kicks off the load.
  static Route<void> route(String slug) {
    return MaterialPageRoute(
      builder: (context) => BlocProvider(
        create: (context) =>
            DetailsCubit(context.read<KinostrainApi>(), slug)..load(),
        child: const DetailsPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DetailsCubit, DetailsState>(
      builder: (context, state) {
        if (state.status.isFailure) {
          return Scaffold(
            appBar: AppBar(),
            body: ErrorView(
              message: state.error ?? 'Не вдалося завантажити',
              onRetry: context.read<DetailsCubit>().load,
            ),
          );
        }
        if (state.details == null) {
          return Scaffold(appBar: AppBar(), body: const LoadingView());
        }
        return Scaffold(body: _DetailsBody(details: state.details!));
      },
    );
  }
}

class _DetailsBody extends StatelessWidget {
  const _DetailsBody({required this.details});

  final ContentDetails details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final season = details.latestPlayableSeason;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          expandedHeight: 300,
          pinned: true,
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                PosterImage(url: details.sliderUrl ?? details.posterUrl),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        theme.scaffoldBackgroundColor,
                      ],
                      stops: const [0.45, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details.name,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (details.originalName != details.name)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      details.originalName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                _Facts(details: details),
                const SizedBox(height: 14),
                _WatchButton(details: details, season: season),
                if (details.shortDescription != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    details.shortDescription!,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                ],
                if (details.genres.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final genre in details.genres)
                        Chip(
                          label: Text(genre.name),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        if (details.cast.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SectionHeader(title: 'Актори')),
          SliverToBoxAdapter(child: CastRail(credits: details.cast)),
        ],
        if (details.directors.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Text(
                'Режисер: ${details.directors.map((d) => d.name).join(', ')}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
        if (details.isSeries && details.seasons.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SectionHeader(title: 'Сезони')),
          SliverToBoxAdapter(child: _Seasons(seasons: details.seasons)),
        ],
        if (details.franchise != null) ...[
          SliverToBoxAdapter(
            child: SectionHeader(title: details.franchise!.name),
          ),
          SliverToBoxAdapter(
            child: FranchiseRail(
              franchise: details.franchise!,
              onOpen: (slug) => Navigator.of(
                context,
              ).pushReplacement(DetailsPage.route(slug)),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.details});

  final ContentDetails details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        if (details.imdbMark != null && details.imdbMark != 0) ...[
          const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF5C518)),
          const SizedBox(width: 4),
          Text(
            ratingLabel(details.imdbMark),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            metaLine([
              details.yearStart?.toString(),
              details.time,
              details.country,
              details.ageRestrictions == null
                  ? null
                  : '${details.ageRestrictions}+',
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// The primary action. Disabled — with a reason — when nothing is playable,
/// which the API expresses either as `rightsBlocked` or as an empty player map.
class _WatchButton extends StatelessWidget {
  const _WatchButton({required this.details, required this.season});

  final ContentDetails details;
  final Season? season;

  @override
  Widget build(BuildContext context) {
    if (season == null) {
      final blocked = details.seasons.any((s) => s.rightsBlocked);
      return FilledButton.icon(
        onPressed: null,
        icon: const Icon(Icons.block_rounded),
        label: Text(blocked ? 'Недоступно через права' : 'Поки немає джерел'),
      );
    }

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => WatchSheet.show(context, season!),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Дивитись'),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          season!.availablePlayers().map(providerLabel).join(' · '),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Seasons extends StatelessWidget {
  const _Seasons({required this.seasons});

  final List<Season> seasons;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final season in seasons)
          ListTile(
            title: Text('Сезон ${season.number}'),
            subtitle: Text(
              metaLine([
                '${season.readyEpisodesCount} епізодів',
                season.rightsBlocked ? 'заблоковано' : null,
              ]),
            ),
            trailing: season.isPlayable
                ? const Icon(Icons.play_circle_outline_rounded)
                : null,
            onTap: season.isPlayable
                ? () => WatchSheet.show(context, season)
                : null,
          ),
      ],
    );
  }
}
