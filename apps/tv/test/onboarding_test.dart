import 'package:flutter_test/flutter_test.dart';
import 'package:launcher/data/iptv_store.dart';
import 'package:launcher/data/network_probe.dart';
import 'package:launcher/data/onboarding_store.dart';
import 'package:launcher/data/settings_store.dart';
import 'package:launcher/data/steam_store.dart';
import 'package:launcher/data/sweet_tv_store.dart';
import 'package:launcher/features/onboarding/onboarding_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A probe that answers instantly and records that it was asked.
class FakeProbe extends NetworkProbe {
  FakeProbe({this.report = _ukraine});

  static const _ukraine = NetworkReport(
    ip: '92.0.0.1',
    countryCode: 'UA',
    countryName: 'Ukraine',
    isp: 'Test ISP',
    catalogueReachable: true,
    megabitsPerSecond: 42,
  );

  final NetworkReport report;
  int runs = 0;

  @override
  Future<NetworkReport> run() async {
    runs++;
    return report;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OnboardingStore store;
  late FakeProbe probe;
  late SettingsStore settings;
  late SweetTvStore sweet;
  late IptvStore iptv;
  late SteamStore steam;
  late OnboardingCubit cubit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await OnboardingStore.open();
    probe = FakeProbe();
    settings = await SettingsStore.open();
    sweet = await SweetTvStore.open();
    iptv = await IptvStore.open();
    steam = await SteamStore.open();
    cubit = OnboardingCubit(store, probe, settings, sweet, iptv, steam);
  });

  /// Walks the questions the wizard now asks before the account one, taking
  /// every default. The tests below are about what comes after.
  Future<void> throughSetup() async {
    cubit.start();
    await cubit.confirmSections();
    await cubit.chooseTv(wanted: false);
    await cubit.chooseFun(wanted: true);
  }

  group('store', () {
    test('a fresh box has not been set up', () {
      final state = store.read();

      expect(state.completed, isFalse);
      expect(state.account, AccountMode.anonymous);
      expect(state.support, SupportChoice.none);
      expect(state.bandwidthConsent, isFalse);
      expect(state.isSharingBandwidth, isFalse);
    });

    test('answers survive a restart', () async {
      await store.save(
        const OnboardingState(
          completed: true,
          account: AccountMode.guest,
          support: SupportChoice.bandwidth,
          bandwidthConsent: true,
        ),
      );

      final reopened = await OnboardingStore.open();

      expect(reopened.read().completed, isTrue);
      expect(reopened.read().account, AccountMode.guest);
      expect(reopened.read().isSharingBandwidth, isTrue);
    });

    test('an unknown stored value falls back rather than throwing', () async {
      SharedPreferences.setMockInitialValues({
        'onboarding.account': 'something-this-build-does-not-know',
        'onboarding.support': 'nor-this',
      });

      final reopened = await OnboardingStore.open();

      expect(reopened.read().account, AccountMode.anonymous);
      expect(reopened.read().support, SupportChoice.none);
    });

    test('reset puts the box back into setup', () async {
      await store.save(const OnboardingState(completed: true));
      expect(store.completedListenable.value, isTrue);

      await store.reset();

      expect(store.read().completed, isFalse);
      expect(
        store.completedListenable.value,
        isFalse,
        reason: 'the app listens to this to re-enter the flow',
      );
    });
  });

  group('consent is separate from the choice', () {
    test(
      'picking "share my connection" does not consent to anything',
      () async {
        await cubit.chooseSupport(SupportChoice.bandwidth);

        expect(cubit.state.step, OnboardingStep.bandwidthConsent);
        expect(cubit.state.answers.bandwidthConsent, isFalse);
        expect(cubit.state.answers.isSharingBandwidth, isFalse);
        expect(store.read().bandwidthConsent, isFalse);
        expect(probe.runs, 0, reason: 'the flow waits on the consent screen');
      },
    );

    test('agreeing sets both halves', () async {
      await cubit.chooseSupport(SupportChoice.bandwidth);

      await cubit.answerBandwidthConsent(agreed: true);

      expect(cubit.state.answers.support, SupportChoice.bandwidth);
      expect(cubit.state.answers.bandwidthConsent, isTrue);
      expect(cubit.state.answers.isSharingBandwidth, isTrue);
      expect(store.read().isSharingBandwidth, isTrue);
    });

    test('declining leaves nothing half-agreed', () async {
      await cubit.chooseSupport(SupportChoice.bandwidth);

      await cubit.answerBandwidthConsent(agreed: false);

      expect(cubit.state.answers.support, SupportChoice.none);
      expect(cubit.state.answers.bandwidthConsent, isFalse);
      expect(store.read().support, SupportChoice.none);
    });

    test('moving off bandwidth clears a consent given earlier', () async {
      await cubit.chooseSupport(SupportChoice.bandwidth);
      await cubit.answerBandwidthConsent(agreed: true);
      expect(cubit.state.answers.isSharingBandwidth, isTrue);

      await cubit.chooseSupport(SupportChoice.donation);

      expect(cubit.state.answers.bandwidthConsent, isFalse);
      expect(store.read().bandwidthConsent, isFalse);
    });

    test('consent alone is not sharing', () {
      const state = OnboardingState(
        support: SupportChoice.none,
        bandwidthConsent: true,
      );

      expect(state.isSharingBandwidth, isFalse);
    });
  });

  group('what the box will carry', () {
    test('every section is on until one is taken away', () {
      expect(cubit.state.sections, hasLength(5));
      expect(cubit.state.sections, contains('anime'));
    });

    test('the first question is what to watch, not who you are', () {
      cubit.start();

      expect(cubit.state.step, OnboardingStep.content);
    });

    test('a section switched off is written as a hidden row', () async {
      cubit.toggleSection('anime');
      await cubit.confirmSections();

      expect(settings.value.showsRail('anime'), isFalse);
      expect(settings.value.showsRail('movies'), isTrue);
      expect(cubit.state.step, OnboardingStep.tv);
    });

    test('the last section cannot be taken away', () {
      for (final id in [
        'movies',
        'serials',
        'cartoonMovies',
        'cartoonSeries',
      ]) {
        cubit.toggleSection(id);
      }
      expect(cubit.state.sections, hasLength(1));

      cubit.toggleSection('anime');

      expect(
        cubit.state.sections,
        hasLength(1),
        reason:
            'a box with no sections has an empty home and no way to say why',
      );
    });

    test(
      'no television takes the tab, the row and the sources with it',
      () async {
        await cubit.chooseTv(wanted: false);

        expect(settings.value.showsTab('tv'), isFalse);
        expect(settings.value.showsRail('tv'), isFalse);
        expect(sweet.enabled, isFalse);
        expect(iptv.usesDefaults, isFalse);
        expect(cubit.state.step, OnboardingStep.fun);
      },
    );

    test('wanting television asks where the channels come from', () async {
      await cubit.chooseTv(wanted: true);

      expect(cubit.state.step, OnboardingStep.tvSources);
    });

    test('the chosen sources are the ones switched on', () async {
      await cubit.chooseTv(wanted: true);
      cubit.toggleTvSource(OnboardingViewState.playlistSource);
      await cubit.confirmTvSources();

      expect(sweet.enabled, isTrue);
      expect(
        iptv.usesDefaults,
        isFalse,
        reason: 'the public lists were switched off',
      );
      expect(settings.value.showsTab('tv'), isTrue);
    });

    test('every source off is the same answer as no television', () async {
      await cubit.chooseTv(wanted: true);
      cubit.toggleTvSource(OnboardingViewState.sweetSource);
      cubit.toggleTvSource(OnboardingViewState.playlistSource);
      await cubit.confirmTvSources();

      expect(
        settings.value.showsTab('tv'),
        isFalse,
        reason: 'an empty tab is worse than no tab',
      );
    });

    test('no games takes the tab and stops the network scan', () async {
      await cubit.chooseFun(wanted: false);

      expect(settings.value.showsTab('fun'), isFalse);
      expect(steam.enabled, isFalse);
      expect(cubit.state.step, OnboardingStep.account);
    });

    test('wanting games leaves both on', () async {
      await cubit.chooseFun(wanted: true);

      expect(settings.value.showsTab('fun'), isTrue);
      expect(steam.enabled, isTrue);
    });

    test('the offered sections are the catalogue ones, and nothing else', () {
      expect(
        OnboardingViewState.catalogueSections.map((rail) => rail.id).toSet(),
        cubit.state.sections,
        reason: 'the default set is spelled out by hand and must not drift',
      );
    });
  });

  group('walking the flow', () {
    test('starts at the welcome screen', () {
      expect(cubit.state.step, OnboardingStep.welcome);
    });

    test('anonymous goes straight to support', () async {
      await throughSetup();
      expect(cubit.state.step, OnboardingStep.account);

      await cubit.chooseAccount(AccountMode.anonymous);

      expect(cubit.state.step, OnboardingStep.support);
      expect(store.read().account, AccountMode.anonymous);
    });

    test('pairing is a detour, and can be left as a guest', () async {
      await cubit.chooseAccount(AccountMode.linked);
      expect(cubit.state.step, OnboardingStep.pairing);

      cubit.skipPairing();

      expect(cubit.state.step, OnboardingStep.support);
      expect(cubit.state.answers.account, AccountMode.guest);
    });

    test('declining support measures the connection', () async {
      await cubit.chooseSupport(SupportChoice.none);

      expect(cubit.state.step, OnboardingStep.network);
      expect(probe.runs, 1);
      expect(cubit.state.report?.countryCode, 'UA');
      expect(cubit.state.probing, isFalse);
    });

    test('the probe can be run again', () async {
      await cubit.chooseSupport(SupportChoice.none);

      await cubit.runProbe();

      expect(probe.runs, 2);
    });

    test('nothing is marked complete until the last screen', () async {
      await cubit.chooseAccount(AccountMode.guest);
      await cubit.chooseSupport(SupportChoice.donation);
      cubit.showDone();
      expect(
        store.read().completed,
        isFalse,
        reason: 'an interrupted setup should run again next boot',
      );

      await cubit.finish();

      expect(store.read().completed, isTrue);
      expect(store.completedListenable.value, isTrue);
    });
  });

  group('what the network report says', () {
    test('a box outside Ukraine is flagged', () {
      const report = NetworkReport(
        ip: '1.2.3.4',
        countryCode: 'PL',
        countryName: 'Poland',
        isp: 'Test',
        catalogueReachable: true,
        megabitsPerSecond: 50,
      );

      expect(report.isInUkraine, isFalse);
      expect(report.locationUnknown, isFalse);
    });

    test('three hosts failing together reads as no network', () {
      const report = NetworkReport(
        ip: null,
        countryCode: null,
        countryName: null,
        isp: null,
        catalogueReachable: false,
        megabitsPerSecond: null,
      );

      expect(report.isOffline, isTrue);
    });

    test('a blocked catalogue is not the same as being offline', () {
      // Geo and the speed host answered; only the catalogue did not. Joining a
      // Wi-Fi would fix nothing here.
      const report = NetworkReport(
        ip: '1.2.3.4',
        countryCode: 'UA',
        countryName: 'Ukraine',
        isp: 'Test',
        catalogueReachable: false,
        megabitsPerSecond: 40,
      );

      expect(report.isOffline, isFalse);
      expect(report.catalogueReachable, isFalse);
    });

    test('a failed lookup says nothing rather than guessing', () {
      const report = NetworkReport(
        ip: null,
        countryCode: null,
        countryName: null,
        isp: null,
        catalogueReachable: true,
        megabitsPerSecond: null,
      );

      expect(report.locationUnknown, isTrue);
      expect(report.isInUkraine, isFalse);
      expect(report.isFastEnough, isFalse);
    });

    test('eight megabits is the bar for 1080p', () {
      NetworkReport at(double mbps) => NetworkReport(
        ip: null,
        countryCode: 'UA',
        countryName: 'Ukraine',
        isp: null,
        catalogueReachable: true,
        megabitsPerSecond: mbps,
      );

      expect(at(7.9).isFastEnough, isFalse);
      expect(at(8).isFastEnough, isTrue);
    });
  });
}
