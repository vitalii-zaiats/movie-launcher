import 'package:flutter/material.dart';

import '../core/labels.dart';

/// IMDb score chip drawn over a poster.
class RatingBadge extends StatelessWidget {
  const RatingBadge({required this.mark, super.key});

  final double? mark;

  @override
  Widget build(BuildContext context) {
    if (mark == null || mark == 0) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 13, color: Color(0xFFF5C518)),
            const SizedBox(width: 3),
            Text(
              ratingLabel(mark),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
