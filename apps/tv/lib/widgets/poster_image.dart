import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/nocturne.dart';

/// A remote image with a placeholder that holds the layout while it loads.
///
/// Every poster and backdrop goes through here, so the disk cache is shared —
/// a box scrolls the same rails every evening and should not refetch them.
class PosterImage extends StatelessWidget {
  const PosterImage({
    required this.url,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.placeholderIcon = Icons.movie_outlined,
    super.key,
  });

  final String? url;
  final BoxFit fit;
  final BorderRadius borderRadius;

  /// What stands in while the image loads, or instead of it. A film gets a
  /// clapperboard; a channel or an app wants something else, and the wrong
  /// glyph reads as a broken image rather than a missing one.
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final placeholder = DecoratedBox(
      decoration: const BoxDecoration(color: Nocturne.neutral900),
      child: Center(
        child: Icon(
          placeholderIcon,
          size: context.px(40),
          color: Nocturne.neutral700,
        ),
      ),
    );

    return ClipRRect(
      borderRadius: borderRadius,
      child: url == null
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url!,
              fit: fit,
              fadeInDuration: const Duration(milliseconds: 200),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
