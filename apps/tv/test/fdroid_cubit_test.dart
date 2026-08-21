import 'package:fdroid/fdroid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/features/fdroid/fdroid_cubit.dart';

import 'support/fake_fdroid.dart';

void main() {
  late FakeCatalogue catalogue;
  late FdroidClient client;

  setUp(() {
    catalogue = FakeCatalogue();
    client = FdroidClient(fetch: catalogue.call);
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 500));

  test('one letter never reaches the catalogue', () async {
    final cubit = FdroidSearchCubit(client);

    cubit.type('v');
    await settle();

    expect(cubit.state.isTooShort, isTrue);
    expect(catalogue.asked, isEmpty);
    await cubit.close();
  });

  test('a burst of keystrokes makes one request', () async {
    final cubit = FdroidSearchCubit(client);

    for (final letter in 'vlc'.split('')) {
      cubit.type(letter);
    }
    await settle();

    expect(catalogue.asked, hasLength(1));
    expect(catalogue.asked.single.queryParameters['q'], 'vlc');
    await cubit.close();
  });

  test('fills the results from the catalogue', () async {
    final cubit = FdroidSearchCubit(client);

    cubit.type('v');
    cubit.type('l');
    cubit.type('c');
    await settle();

    expect(cubit.state.status.isSuccess, isTrue);
    expect(
      cubit.state.results.map((app) => app.packageName),
      contains('org.videolan.vlc'),
    );
    await cubit.close();
  });

  test('backspacing below two letters clears the results', () async {
    final cubit = FdroidSearchCubit(client);
    cubit.type('v');
    cubit.type('l');
    cubit.type('c');
    await settle();
    expect(cubit.state.results, isNotEmpty);

    cubit.backspace();
    cubit.backspace();

    expect(cubit.state.results, isEmpty);
    await cubit.close();
  });

  test('an earlier, slower answer does not overwrite a later one', () async {
    catalogue.latency = const Duration(milliseconds: 200);
    final cubit = FdroidSearchCubit(client);

    cubit.type('v');
    cubit.type('l');
    cubit.type('c');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    // A second query goes out while the first is still in the air.
    catalogue.latency = Duration.zero;
    catalogue.emptyNext = true;
    cubit.type('x');
    await settle();

    expect(
      cubit.state.results,
      isEmpty,
      reason: 'the last query typed is the one on screen',
    );
    await cubit.close();
  });

  test('a dead catalogue is a message, not a crash', () async {
    final cubit = FdroidSearchCubit(
      FdroidClient(fetch: (url) => throw const FdroidException('впало')),
    );

    cubit.type('v');
    cubit.type('l');
    cubit.type('c');
    await settle();

    expect(cubit.state.status.isFailure, isTrue);
    expect(cubit.state.error, isNotNull);
    await cubit.close();
  });

  test('closing mid-flight drops the pending request', () async {
    catalogue.latency = const Duration(milliseconds: 100);
    final cubit = FdroidSearchCubit(client);
    cubit.type('v');
    cubit.type('l');
    cubit.type('c');

    await cubit.close();
    await settle();

    // Emitting after close would throw; reaching here means it did not.
    expect(cubit.isClosed, isTrue);
  });
}
