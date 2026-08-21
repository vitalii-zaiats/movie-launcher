import '../json.dart';

/// One episode of a season.
class Episode {
  const Episode({
    required this.number,
    this.name,
    this.airDate,
    this.ready = false,
  });

  factory Episode.fromJson(JsonMap json) => Episode(
    number: json.requireInt('number', owner: 'Episode'),
    name: json.stringOrNull('name'),
    airDate: json.dateTimeOrNull('airDate'),
    ready: json.boolOr('ready'),
  );

  /// 1-based episode number, and the key into the season's player map.
  final int number;

  /// Episode title, when the API has one.
  final String? name;

  /// Broadcast date, sent as a plain `YYYY-MM-DD`.
  final DateTime? airDate;

  /// Whether the episode is published. An unreleased episode is still listed,
  /// with no streams behind it.
  final bool ready;

  JsonMap toJson() => {
    'number': number,
    'name': name,
    'airDate': airDate?.toIso8601String(),
    'ready': ready,
  };

  @override
  bool operator ==(Object other) =>
      other is Episode &&
      other.number == number &&
      other.name == name &&
      other.airDate == airDate &&
      other.ready == ready;

  @override
  int get hashCode => Object.hash(number, name, airDate, ready);

  @override
  String toString() => 'Episode($number${ready ? '' : ', unreleased'})';
}
