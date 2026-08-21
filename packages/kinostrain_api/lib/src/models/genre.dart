import '../json.dart';

/// A genre as returned inside cards, details and `/catalog/filters`.
///
/// [slug] is what `/catalog?genres=` expects.
class Genre {
  const Genre({required this.name, required this.slug});

  factory Genre.fromJson(JsonMap json) => Genre(
    name: json.requireString('name', owner: 'Genre'),
    slug: json.requireString('slug', owner: 'Genre'),
  );

  /// Localised label, e.g. `Бойовик`.
  final String name;

  /// Query value, e.g. `bojovik`.
  final String slug;

  JsonMap toJson() => {'name': name, 'slug': slug};

  @override
  bool operator ==(Object other) =>
      other is Genre && other.name == name && other.slug == slug;

  @override
  int get hashCode => Object.hash(name, slug);

  @override
  String toString() => 'Genre($slug)';
}
