import 'package:flutter_test/flutter_test.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:launcher/features/search/search_cubit.dart';

import 'support/fake_api.dart';

void main() {
  /// Long enough for the cubit's own debounce to elapse.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 420));

  test('does not query below two characters', () async {
    final transport = FakeTransport(homeRoutes());
    final cubit = SearchCubit(KinostrainApi(transport: transport));

    cubit.type('м');
    await settle();

    expect(transport.requests, isEmpty);
    expect(cubit.state.isTooShort, isTrue);
    expect(cubit.state.results, isEmpty);
  });

  test('collapses a burst of keystrokes into one request', () async {
    final transport = FakeTransport(homeRoutes());
    final cubit = SearchCubit(KinostrainApi(transport: transport));

    // What a D-pad keyboard produces as somebody spells a word.
    cubit.type('м');
    cubit.type('е');
    cubit.type('р');
    cubit.type('ц');
    await settle();

    expect(transport.requests, hasLength(1));
    expect(transport.requests.single.url.queryParameters['q'], 'мерц');
    expect(cubit.state.results, isNotEmpty);
  });

  test('keeps the matched span the server marked', () async {
    final cubit = SearchCubit(
      KinostrainApi(transport: FakeTransport(homeRoutes())),
    );

    cubit.type('м');
    cubit.type('е');
    await settle();

    final spans = cubit.state.results.single.nameSpans();
    expect(spans.any((span) => span.matched), isTrue);
  });

  test('backspacing below two characters clears the results', () async {
    final cubit = SearchCubit(
      KinostrainApi(transport: FakeTransport(homeRoutes())),
    );
    cubit.type('м');
    cubit.type('е');
    await settle();
    expect(cubit.state.results, isNotEmpty);

    cubit.backspace();
    await settle();

    expect(cubit.state.results, isEmpty);
    expect(cubit.state.query, 'м');
  });

  test('clear empties the query', () async {
    final cubit = SearchCubit(
      KinostrainApi(transport: FakeTransport(homeRoutes())),
    );
    cubit.type('м');
    cubit.type('е');
    await settle();

    cubit.clear();
    await settle();

    expect(cubit.state.query, isEmpty);
    expect(cubit.state.results, isEmpty);
  });

  test('reports a failure the screen can show', () async {
    final cubit = SearchCubit(
      KinostrainApi(transport: FakeTransport(const {})),
    );

    cubit.type('м');
    cubit.type('е');
    await settle();

    expect(cubit.state.status.isFailure, isTrue);
    expect(cubit.state.error, isNotNull);
  });
}
