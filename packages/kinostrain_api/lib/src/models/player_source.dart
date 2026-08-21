import '../json.dart';

/// One playable stream offered by a hosting provider.
///
/// A season can list several sources for the same provider — typically
/// different dubs or voice-overs, distinguished by [name].
class PlayerSource {
  const PlayerSource({required this.name, required this.link});

  factory PlayerSource.fromJson(JsonMap json) => PlayerSource(
    name: json.stringOrNull('name') ?? '',
    link: json.requireString('link', owner: 'PlayerSource'),
  );

  /// Label of the dub / release group, e.g. `DniproFilm`.
  final String name;

  /// Embeddable player URL on the provider's domain, e.g.
  /// `https://ashdi.vip/vod/276636`.
  final String link;

  JsonMap toJson() => {'name': name, 'link': link};

  @override
  bool operator ==(Object other) =>
      other is PlayerSource && other.name == name && other.link == link;

  @override
  int get hashCode => Object.hash(name, link);

  @override
  String toString() => 'PlayerSource($name -> $link)';
}
