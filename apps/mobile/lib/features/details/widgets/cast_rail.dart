import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../widgets/poster_image.dart';

/// Round headshots with name and role underneath.
class CastRail extends StatelessWidget {
  const CastRail({required this.credits, super.key});

  final List<Credit> credits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: credits.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final credit = credits[index];
          return SizedBox(
            width: 80,
            child: Column(
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: PosterImage(
                    url: credit.posterUrl,
                    borderRadius: BorderRadius.circular(36),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  credit.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (credit.character != null)
                  Text(
                    credit.character!,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
