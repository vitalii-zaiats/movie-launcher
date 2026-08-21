/// Gender code attached to people (cast, directors, `/persons`).
///
/// The captured payloads only ever contain `0`, `1` and `2`; the mapping below
/// follows the TMDB convention the codes appear to come from. Unknown codes
/// fall back to [Gender.unspecified] and keep their original [code].
enum Gender {
  unspecified(0),
  female(1),
  male(2);

  const Gender(this.code);

  final int code;

  static Gender fromCode(int? code) {
    for (final gender in values) {
      if (gender.code == code) return gender;
    }
    return Gender.unspecified;
  }
}
