import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../core/labels.dart';
import '../../../widgets/poster_image.dart';

/// Other titles in the same collection; the current one is marked and inert.
class FranchiseRail extends StatelessWidget {
  const FranchiseRail({
    required this.franchise,
    required this.onOpen,
    super.key,
  });

  final Franchise franchise;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 220,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: franchise.items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final item = franchise.items[index];

          return SizedBox(
            width: 110,
            child: InkWell(
              onTap: item.isCurrent ? null : () => onOpen(item.slug),
              borderRadius: BorderRadius.circular(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Opacity(
                      opacity: item.isCurrent ? 0.45 : 1,
                      child: PosterImage(
                        url: item.posterUrl,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    metaLine([
                      item.year?.toString(),
                      item.isCurrent ? 'зараз' : null,
                    ]),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
