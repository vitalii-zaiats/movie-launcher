import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../core/labels.dart';
import 'poster_image.dart';
import 'rating_badge.dart';

/// The tappable poster tile used by both the grid and the horizontal rails.
class PosterCard extends StatelessWidget {
  const PosterCard({required this.card, required this.onTap, super.key});

  final ContentCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                PosterImage(
                  url: card.posterUrl,
                  borderRadius: BorderRadius.circular(12),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: RatingBadge(mark: card.imdbMark),
                ),
                if (card.isSeries && card.seasonsCount > 1)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _SeasonBadge(count: card.seasonsCount),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            card.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.2),
          ),
          Text(
            metaLine([
              card.yearLabel,
              card.genres.isEmpty ? null : card.genres.first.name,
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SeasonBadge extends StatelessWidget {
  const _SeasonBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Text(
          '$count сез.',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
