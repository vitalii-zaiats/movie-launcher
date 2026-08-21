import 'package:kinostrain_api/kinostrain_api.dart';

/// Turns a client failure into something worth showing a user.
///
/// `KinostrainException` is sealed, so the switch below covers every case the
/// API client can raise and the analyzer says so.
String describeError(Object error) {
  if (error is! KinostrainException) return 'Щось пішло не так';

  return switch (error) {
    KinostrainHttpException(isNotFound: true) => 'Цього вже немає в каталозі',
    KinostrainHttpException(isRateLimited: true) =>
      'Забагато запитів. Спробуйте за хвилину',
    KinostrainHttpException(isServerError: true) =>
      'Сервіс тимчасово недоступний',
    KinostrainHttpException(:final statusCode) =>
      'Помилка сервера ($statusCode)',
    KinostrainNetworkException() => 'Немає зʼєднання з мережею',
    KinostrainSerializationException() => 'Несподівана відповідь сервера',
  };
}
