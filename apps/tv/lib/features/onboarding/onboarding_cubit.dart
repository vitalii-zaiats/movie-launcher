import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../core/home_rails.dart';
import '../../core/nav_tab.dart';
import '../../data/iptv_store.dart';
import '../../data/network_probe.dart';
import '../../data/onboarding_store.dart';
import '../../data/settings_store.dart';
import '../../data/steam_store.dart';
import '../../data/sweet_tv_store.dart';

/// The screens first run walks through, in order.
enum OnboardingStep {
  welcome,

  /// Which catalogue sections this box should carry. Asked first, because it
  /// is the only question whose answer somebody already knows.
  content,

  /// Whether live television is wanted at all, and from where.
  tv,
  tvSources,

  /// Whether the games section is wanted.
  fun,

  account,

  /// Only reached by choosing to pair now.
  pairing,

  support,

  /// Only reached by choosing to share the connection. Separate from
  /// [support] on purpose: consent to that has to be given on its own screen,
  /// not collected by picking an item off a list.
  bandwidthConsent,

  network,
  done,
}

class OnboardingViewState extends Equatable {
  const OnboardingViewState({
    this.step = OnboardingStep.welcome,
    this.answers = const OnboardingState(),
    this.report,
    this.probing = false,
    this.sections = _allSections,
    this.wantsTv = true,
    this.tvSources = _allTvSources,
    this.wantsFun = true,
  });

  /// Everything on to begin with: the wizard asks what to *take away*, which
  /// is a shorter conversation than asking what to add.
  ///
  /// Spelled out rather than built from [HomeRailId], because a default has to
  /// be a constant and a loop is not one. `catalogueSections` below is the
  /// derived list, and a test holds the two together.
  static const _allSections = {
    'movies',
    'serials',
    'cartoonMovies',
    'cartoonSeries',
    'anime',
  };

  /// The sections the wizard offers, in the order the home screen shows them.
  static List<HomeRailId> get catalogueSections => [
    for (final rail in HomeRailId.values)
      if (rail.type != null) rail,
  ];

  static const _allTvSources = {sweetSource, playlistSource};

  /// sweet.tv's free channels.
  static const sweetSource = 'sweet';

  /// The built-in public M3U lists.
  static const playlistSource = 'playlists';

  /// Catalogue sections that are on, by [HomeRailId.id].
  final Set<String> sections;

  final bool wantsTv;

  /// Which channel sources are on, when [wantsTv].
  final Set<String> tvSources;

  final bool wantsFun;

  final OnboardingStep step;
  final OnboardingState answers;

  /// Filled in once the network step has run.
  final NetworkReport? report;

  final bool probing;

  OnboardingViewState copyWith({
    OnboardingStep? step,
    OnboardingState? answers,
    NetworkReport? report,
    bool? probing,
    Set<String>? sections,
    bool? wantsTv,
    Set<String>? tvSources,
    bool? wantsFun,
  }) => OnboardingViewState(
    step: step ?? this.step,
    answers: answers ?? this.answers,
    report: report ?? this.report,
    probing: probing ?? this.probing,
    sections: sections ?? this.sections,
    wantsTv: wantsTv ?? this.wantsTv,
    tvSources: tvSources ?? this.tvSources,
    wantsFun: wantsFun ?? this.wantsFun,
  );

  @override
  List<Object?> get props => [
    step,
    answers.completed,
    answers.account,
    answers.support,
    answers.bandwidthConsent,
    report?.ip,
    report?.megabitsPerSecond,
    probing,
    sections,
    wantsTv,
    tvSources,
    wantsFun,
  ];
}

/// Walks first run, and writes down what it settled.
class OnboardingCubit extends Cubit<OnboardingViewState> {
  OnboardingCubit(
    this._store,
    this._probe,
    this._settings,
    this._sweet,
    this._iptv,
    this._steam,
  ) : super(const OnboardingViewState());

  final OnboardingStore _store;
  final NetworkProbe _probe;
  final SettingsStore _settings;
  final SweetTvStore _sweet;
  final IptvStore _iptv;
  final SteamStore _steam;

  void start() => emit(state.copyWith(step: OnboardingStep.content));

  /// Adds or removes one catalogue section.
  ///
  /// The last one cannot be taken away: a box with no sections at all has an
  /// empty home screen and no way to say why.
  void toggleSection(String id) {
    final next = {...state.sections};
    if (!next.remove(id)) {
      next.add(id);
    } else if (next.isEmpty) {
      return;
    }
    emit(state.copyWith(sections: next));
  }

  /// Writes the sections and moves on.
  ///
  /// A section switched off here is a row the home screen never asks the API
  /// for — the saving is the round trip, not the widget.
  Future<void> confirmSections() async {
    for (final rail in HomeRailId.values) {
      if (rail.type == null) continue;
      await _settings.setRail(rail.id, shown: state.sections.contains(rail.id));
    }
    emit(state.copyWith(step: OnboardingStep.tv));
  }

  Future<void> chooseTv({required bool wanted}) async {
    emit(state.copyWith(wantsTv: wanted));
    if (wanted) {
      emit(state.copyWith(step: OnboardingStep.tvSources));
      return;
    }

    await _applyTv();
    emit(state.copyWith(step: OnboardingStep.fun));
  }

  void toggleTvSource(String id) {
    final next = {...state.tvSources};
    if (!next.remove(id)) next.add(id);
    emit(state.copyWith(tvSources: next));
  }

  Future<void> confirmTvSources() async {
    // Every source off is the same answer as "no television", and saying so
    // beats leaving an empty tab behind.
    if (state.tvSources.isEmpty) {
      emit(state.copyWith(wantsTv: false));
    }
    await _applyTv();
    emit(state.copyWith(step: OnboardingStep.fun));
  }

  Future<void> chooseFun({required bool wanted}) async {
    emit(state.copyWith(wantsFun: wanted));

    await _settings.setTab(NavTab.fun.id, shown: wanted);
    // Nothing to find means nothing to look for: the network scan goes quiet
    // with the section it feeds.
    await _steam.setEnabled(wanted);

    emit(state.copyWith(step: OnboardingStep.account));
  }

  Future<void> _applyTv() async {
    final on = state.wantsTv;
    await _settings.setTab(NavTab.tv.id, shown: on);
    await _settings.setRail(HomeRailId.tv.id, shown: on);
    await _sweet.setEnabled(
      on && state.tvSources.contains(OnboardingViewState.sweetSource),
    );
    await _iptv.setUsesDefaults(
      on && state.tvSources.contains(OnboardingViewState.playlistSource),
    );
  }

  /// Anonymous and guest both go straight on; pairing takes a detour.
  Future<void> chooseAccount(AccountMode mode) async {
    final answers = state.answers.copyWith(account: mode);
    emit(
      state.copyWith(
        answers: answers,
        step: mode == AccountMode.linked
            ? OnboardingStep.pairing
            : OnboardingStep.support,
      ),
    );
    await _store.save(answers);
  }

  /// Leaves pairing without an account — the box stays usable either way.
  void skipPairing() {
    final answers = state.answers.copyWith(account: AccountMode.guest);
    emit(state.copyWith(answers: answers, step: OnboardingStep.support));
    _store.save(answers);
  }

  Future<void> chooseSupport(SupportChoice choice) async {
    // Picking "share my connection" only moves to the consent screen; the flag
    // itself is set there, by an answer to a specific question.
    final answers = state.answers.copyWith(
      support: choice,
      bandwidthConsent: choice == SupportChoice.bandwidth
          ? state.answers.bandwidthConsent
          : false,
    );
    emit(
      state.copyWith(
        answers: answers,
        step: choice == SupportChoice.bandwidth
            ? OnboardingStep.bandwidthConsent
            : OnboardingStep.network,
      ),
    );
    await _store.save(answers);
    if (choice != SupportChoice.bandwidth) await runProbe();
  }

  /// The answer to the consent screen. Declining drops the support choice too,
  /// so nothing is left half-agreed.
  Future<void> answerBandwidthConsent({required bool agreed}) async {
    final answers = state.answers.copyWith(
      support: agreed ? SupportChoice.bandwidth : SupportChoice.none,
      bandwidthConsent: agreed,
    );
    emit(state.copyWith(answers: answers, step: OnboardingStep.network));
    await _store.save(answers);
    await runProbe();
  }

  Future<void> runProbe() async {
    emit(state.copyWith(probing: true));
    final report = await _probe.run();
    if (isClosed) return;
    emit(state.copyWith(report: report, probing: false));
  }

  void showDone() => emit(state.copyWith(step: OnboardingStep.done));

  /// Marks first run as over. Until this lands the flow starts again on the
  /// next boot, which is the right way for an interrupted setup to fail.
  Future<void> finish() async {
    final answers = state.answers.copyWith(completed: true);
    emit(state.copyWith(answers: answers));
    await _store.save(answers);
  }
}
