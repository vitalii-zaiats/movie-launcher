import '../json.dart';

/// A selectable value for the `/catalog?year=` parameter.
///
/// The API mixes single years (`2024`) with ranges (`2006-2010`, `2021-2026`)
/// and one open-ended bucket (`2000-1900`), so the value stays a string.
class YearOption {
  const YearOption({required this.name, required this.slug});

  factory YearOption.fromJson(JsonMap json) => YearOption(
    name: json.requireString('name', owner: 'YearOption'),
    slug: json.requireString('slug', owner: 'YearOption'),
  );

  final String name;

  /// Query value, e.g. `2006-2010`.
  final String slug;

  /// Whether this option covers several years rather than a single one.
  bool get isRange => slug.contains('-');

  JsonMap toJson() => {'name': name, 'slug': slug};

  @override
  bool operator ==(Object other) =>
      other is YearOption && other.name == name && other.slug == slug;

  @override
  int get hashCode => Object.hash(name, slug);

  @override
  String toString() => 'YearOption($slug)';
}
