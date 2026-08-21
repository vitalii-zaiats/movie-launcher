/// The five content sections the API exposes.
///
/// The [slug] is what goes into the `type` query parameter and what the
/// server echoes back in card and detail payloads.
enum ContentType {
  movie('movie'),
  serial('serial'),
  cartoonMovie('cartoon-movie'),
  cartoonSeries('cartoon-series'),
  anime('anime');

  const ContentType(this.slug);

  /// Wire value, e.g. `cartoon-movie`.
  final String slug;

  /// Returns the matching type, or `null` for an unrecognised value.
  ///
  /// Never throws: an API that adds a sixth section must not break parsing of
  /// the five known ones.
  static ContentType? tryParse(String? slug) {
    if (slug == null) return null;
    for (final type in values) {
      if (type.slug == slug) return type;
    }
    return null;
  }

  @override
  String toString() => slug;
}
