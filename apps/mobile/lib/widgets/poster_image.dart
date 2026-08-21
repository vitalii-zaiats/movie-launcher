import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// A remote image with a placeholder that keeps layout stable while it loads.
///
/// Every poster in the app goes through here so the disk cache is shared and
/// a scrolled-past grid does not refetch on the way back.
class PosterImage extends StatelessWidget {
  const PosterImage({
    required this.url,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    super.key,
  });

  final String? url;
  final BoxFit fit;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
              fadeInDuration: const Duration(milliseconds: 180),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
