import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../../widgets/poster_card.dart';

/// Horizontally scrolling row of posters.
class PosterRail extends StatelessWidget {
  const PosterRail({required this.items, required this.onOpen, super.key});

  final List<ContentCard> items;
  final ValueChanged<ContentCard> onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) => SizedBox(
          width: 124,
          child: PosterCard(
            card: items[index],
            onTap: () => onOpen(items[index]),
          ),
        ),
      ),
    );
  }
}
