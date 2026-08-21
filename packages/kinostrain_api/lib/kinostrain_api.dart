/// Typed Dart client for the public kinostrain.com content API.
///
/// Start from [KinostrainApi]; every response is mapped onto the models
/// exported below. The package performs no I/O of its own — pair it with a
/// [KinostrainTransport] implementation such as `package:kinostrain_api_http`.
library;

export 'src/exceptions.dart';
export 'src/json.dart' show JsonMap;
export 'src/kinostrain_api.dart';
export 'src/models/catalog_filters.dart';
export 'src/models/content_card.dart';
export 'src/models/content_details.dart';
export 'src/models/content_type.dart';
export 'src/models/credit.dart';
export 'src/models/episode.dart';
export 'src/models/franchise.dart';
export 'src/models/gender.dart';
export 'src/models/genre.dart';
export 'src/models/page_meta.dart';
export 'src/models/paginated.dart';
export 'src/models/person.dart';
export 'src/models/player_source.dart';
export 'src/models/ready_season.dart';
export 'src/models/search_result.dart';
export 'src/models/season.dart';
export 'src/models/season_frame.dart';
export 'src/models/year_option.dart';
export 'src/transport.dart';
