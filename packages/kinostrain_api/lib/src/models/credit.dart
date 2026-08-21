import '../json.dart';
import 'gender.dart';

/// A person credited on a title — an entry of `cast` or `directors`.
class Credit {
  const Credit({
    required this.name,
    required this.originalName,
    required this.slug,
    required this.gender,
    this.character,
    this.posterUrl,
  });

  factory Credit.fromJson(JsonMap json) {
    const owner = 'Credit';
    return Credit(
      name: json.requireString('name', owner: owner),
      originalName: json.requireString('originalName', owner: owner),
      slug: json.requireString('slug', owner: owner),
      gender: Gender.fromCode(json.intOrNull('gender')),
      character: json.stringOrNull('character'),
      posterUrl: json.stringOrNull('posterUrl'),
    );
  }

  final String name;
  final String originalName;

  /// Matches the `slug` of the same person in `/persons`.
  final String slug;
  final Gender gender;

  /// Role played. Always `null` for directors.
  final String? character;

  final String? posterUrl;

  @override
  bool operator ==(Object other) =>
      other is Credit &&
      other.slug == slug &&
      other.name == name &&
      other.originalName == originalName &&
      other.gender == gender &&
      other.character == character &&
      other.posterUrl == posterUrl;

  @override
  int get hashCode =>
      Object.hash(slug, name, originalName, gender, character, posterUrl);

  @override
  String toString() =>
      character == null ? 'Credit($slug)' : 'Credit($slug as $character)';
}
