import '../equality.dart';
import '../json.dart';
import 'gender.dart';

/// An entry of the `/persons` directory.
class Person {
  const Person({
    required this.name,
    required this.originalName,
    required this.slug,
    required this.gender,
    required this.careerRoles,
    this.posterUrl,
  });

  factory Person.fromJson(JsonMap json) {
    const owner = 'Person';
    return Person(
      name: json.requireString('name', owner: owner),
      originalName: json.requireString('originalName', owner: owner),
      slug: json.requireString('slug', owner: owner),
      gender: Gender.fromCode(json.intOrNull('gender')),
      careerRoles: json.stringList('careerRoles'),
      posterUrl: json.stringOrNull('posterUrl'),
    );
  }

  final String name;
  final String originalName;
  final String slug;
  final Gender gender;

  /// Roles this person is credited with, e.g. `['actor', 'director']`.
  final List<String> careerRoles;

  /// Headshot; `null` when the person has no photo.
  final String? posterUrl;

  bool get isActor => careerRoles.contains('actor');
  bool get isDirector => careerRoles.contains('director');

  @override
  bool operator ==(Object other) =>
      other is Person &&
      other.slug == slug &&
      other.name == name &&
      other.originalName == originalName &&
      other.gender == gender &&
      listEquals(other.careerRoles, careerRoles) &&
      other.posterUrl == posterUrl;

  @override
  int get hashCode => Object.hash(
    slug,
    name,
    originalName,
    gender,
    Object.hashAll(careerRoles),
    posterUrl,
  );

  @override
  String toString() => 'Person($slug)';
}
