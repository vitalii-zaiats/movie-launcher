import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import '../../core/error_message.dart';
import '../details/details_screen.dart';
import 'player_screen.dart';

/// Opens the player for a title whose seasons are already loaded.
///
/// The route is pushed before anything is resolved, so the crossfade starts on
/// the same frame as the button press — the stream lookup happens behind the
/// blurred still the player lands on.
Future<void> openPlayer(
  BuildContext context, {
  required ContentDetails details,
  required Season? season,
  int? episode,
  Duration? resumeAt,
}) {
  final playable =
      season ?? details.latestPlayableSeason ?? details.firstSeason;
  if (playable == null) return Future.value();

  return Navigator.of(context).push(
    PlayerScreen.route(
      details: details,
      season: playable,
      episode: episode,
      resumeAt: resumeAt,
    ),
  );
}

/// The same, from a card — which carries no seasons, so the detail payload has
/// to be fetched first.
///
/// A lookup that fails opens the title's page instead of showing an error over
/// the home screen: it is one button press from there to the same place, and
/// the page can say more about why.
Future<void> openPlayerForSlug(
  BuildContext context, {
  required String slug,
  Duration? resumeAt,
  int? season,
  int? episode,
}) async {
  final api = context.read<KinostrainApi>();
  final messenger = ScaffoldMessenger.of(context);

  ContentDetails details;
  try {
    details = await api.content(slug);
  } on KinostrainException catch (error) {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(describeError(error))));
    return;
  }

  if (!context.mounted) return;

  final target = season == null
      ? null
      : details.seasons.where((s) => s.number == season).firstOrNull;

  if (!details.isPlayable) {
    await Navigator.of(context).push(DetailsScreen.route(slug));
    return;
  }

  await openPlayer(
    context,
    details: details,
    season: target,
    episode: episode,
    resumeAt: resumeAt,
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
