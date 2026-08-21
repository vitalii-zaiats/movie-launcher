import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:mobile/features/details/cubit/details_cubit.dart';

import 'support/fake_api.dart';

void main() {
  test('loads a title and resolves its playable season', () async {
    final api = KinostrainApi(transport: FakeTransport(defaultRoutes()));
    final cubit = DetailsCubit(api, 'movie-1');

    await cubit.load();

    final details = cubit.state.details!;
    expect(cubit.state.status.isSuccess, isTrue);
    expect(details.name, 'Фільм 1');
    expect(details.isPlayable, isTrue);
    expect(details.latestPlayableSeason?.availablePlayers(), ['ashdi']);
  });

  test('a rights-blocked title reports nothing playable', () async {
    final api = KinostrainApi(
      transport: FakeTransport({
        '/content/movie-1': (_) => detailsJson(rightsBlocked: true),
      }),
    );
    final cubit = DetailsCubit(api, 'movie-1');

    await cubit.load();

    expect(cubit.state.details!.isPlayable, isFalse);
    expect(cubit.state.details!.latestPlayableSeason, isNull);
  });

  test('a listed provider with no stream is not offered', () async {
    final api = KinostrainApi(
      transport: FakeTransport({
        '/content/movie-1': (_) => detailsJson(withPlayers: false),
      }),
    );
    final cubit = DetailsCubit(api, 'movie-1');

    await cubit.load();

    final season = cubit.state.details!.seasons.single;
    expect(season.players, ['ashdi', 'tortuga']);
    expect(season.availablePlayers(), isEmpty);
    expect(season.isPlayable, isFalse);
  });

  test('an unknown slug becomes a not-found message', () async {
    final api = KinostrainApi(transport: FakeTransport(const {}));
    final cubit = DetailsCubit(api, 'nope');

    await cubit.load();

    expect(cubit.state.status.isFailure, isTrue);
    expect(cubit.state.error, 'Цього вже немає в каталозі');
  });
}
