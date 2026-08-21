import 'package:flutter/material.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/labels.dart';

/// Lists every stream a season offers, grouped by provider.
///
/// The links point at third-party embed pages, so they open in the browser
/// rather than in an in-app player.
class WatchSheet extends StatelessWidget {
  const WatchSheet({required this.season, super.key});

  final Season season;

  static Future<void> show(BuildContext context, Season season) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => WatchSheet(season: season),
    );
  }

  @override
  Widget build(BuildContext context) {
    final providers = season.availablePlayers();

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Де дивитись',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final provider in providers) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    child: Text(
                      providerLabel(provider),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  for (final source in season.sourcesFor(provider))
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline_rounded),
                      title: Text(
                        source.name.isEmpty
                            ? providerLabel(provider)
                            : source.name,
                      ),
                      subtitle: Text(
                        Uri.parse(source.link).host,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      onTap: () => _open(context, source.link),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, String link) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final launched = await launchUrl(
      Uri.parse(link),
      mode: LaunchMode.externalApplication,
    );

    if (!launched) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не вдалося відкрити плеєр')),
      );
      return;
    }
    navigator.pop();
  }
}
