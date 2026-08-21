import 'package:kinostrain_api/kinostrain_api.dart';

/// Display name for a catalog section.
String contentTypeLabel(ContentType type) => switch (type) {
  ContentType.movie => 'Фільми',
  ContentType.serial => 'Серіали',
  ContentType.cartoonMovie => 'Мультфільми',
  ContentType.cartoonSeries => 'Мультсеріали',
  ContentType.anime => 'Аніме',
};

/// Display name for a streaming provider key.
String providerLabel(String key) => switch (key) {
  'ashdi' => 'Ashdi',
  'tortuga' => 'Tortuga',
  'vidsrc' => 'VidSrc',
  _ => key,
};

/// `7.4` for a rated title, `—` when the API has no score.
String ratingLabel(double? mark) =>
    mark == null || mark == 0 ? '—' : mark.toStringAsFixed(1);

/// Joins the parts of a subtitle line, skipping the ones that are missing.
String metaLine(Iterable<String?> parts) =>
    parts.where((p) => p != null && p.isNotEmpty).join(' · ');
