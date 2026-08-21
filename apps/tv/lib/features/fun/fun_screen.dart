import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:steam_discovery/steam_discovery.dart';

import '../../data/steam_scanner.dart';
import '../../data/steam_store.dart';
import '../../platform/box_for_platform.dart';
import '../../theme/nocturne.dart';
import '../../widgets/focusable.dart';

/// Games, on a box that does not run them.
///
/// Two rows that are not the same kind of thing, and the screen says which is
/// which. **Хмарний геймінг** is somebody else's computer and a subscription.
/// **Ігри поруч** is a machine in this house that answered a broadcast — no
/// account, no monthly fee, and it only appears when it is actually there.
class FunScreen extends StatefulWidget {
  const FunScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const FunScreen());

  /// Steam Link, which is on Google Play and nowhere else.
  static const steamLink = 'com.valvesoftware.steamlink';

  @override
  State<FunScreen> createState() => _FunScreenState();
}

class _FunScreenState extends State<FunScreen> {
  final _box = platformBox;

  List<SteamHost> _hosts = const [];
  var _scanning = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final store = context.read<SteamStore>();
    if (!store.enabled) return;

    setState(() => _scanning = true);
    final hosts = await SteamScanner(clientId: store.clientId).scan();
    if (!mounted) return;
    setState(() {
      _hosts = hosts;
      _scanning = false;
    });
  }

  /// Opens Valve's own app, or the store page when the box has not got it.
  ///
  /// Nothing is handed to it: Steam Link does its own discovery once open, and
  /// there is no documented way to point it at a host. This is a shortcut past
  /// the app drawer, not a remote control.
  Future<void> _openSteamLink() async {
    final messenger = ScaffoldMessenger.of(context);
    final apps = await _box.apps();

    if (apps.any((app) => app.package == FunScreen.steamLink)) {
      await _box.launch(FunScreen.steamLink);
      return;
    }

    if (!await _box.store(FunScreen.steamLink)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('На цій приставці немає магазину застосунків'),
        ),
      );
    }
  }

  /// What a page is told it is talking to.
  ///
  /// A desktop browser, because the sites worth opening this way gate on the
  /// user agent and refuse anything that looks like a television. Said plainly:
  /// this is a lie told to a server, and it is why a page may load and still
  /// not work — a gate passed is not a feature supported.
  static const _desktopAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36 Edg/140.0.0.0';

  Future<void> _open(String url) => _box.openWeb(url, agent: _desktopAgent);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          clipBehavior: Clip.none,
          padding: EdgeInsets.fromLTRB(
            context.px(80),
            context.px(48),
            context.px(80),
            context.px(40),
          ),
          children: [
            Text(
              'Розваги',
              style: TextStyle(
                fontSize: context.sp(38),
                fontWeight: FontWeight.w500,
                color: Nocturne.text,
              ),
            ),
            SizedBox(height: context.px(30)),

            _Heading(
              title: 'Хмарний геймінг',
              note:
                  'Гра йде на чужому сервері. Потрібні акаунт і підписка, '
                  'а керувати доведеться геймпадом — не пультом.',
            ),
            SizedBox(height: context.px(14)),
            _Row(
              children: [
                _Tile(
                  icon: Icons.cloud_outlined,
                  title: 'Xbox Cloud Gaming',
                  note: 'потрібен Game Pass Ultimate',
                  autofocus: true,
                  onSelect: () => _open('https://www.xbox.com/play'),
                ),
                _Tile(
                  icon: Icons.bolt_outlined,
                  title: 'GeForce NOW',
                  note: 'ваші ігри Steam на їхньому ПК',
                  onSelect: () => _open('https://play.geforcenow.com/'),
                ),
                _Tile(
                  icon: Icons.sports_esports_outlined,
                  title: 'Steam Link',
                  note: 'застосунок Valve',
                  onSelect: _openSteamLink,
                ),
              ],
            ),
            SizedBox(height: context.px(34)),

            _Heading(
              title: 'Ігри поруч',
              note: _scanning
                  ? 'Шукаю машини зі Steam у локальній мережі…'
                  : 'Машини зі Steam у цій мережі. Нічого не коштує і нікуди '
                        'не йде за межі дому.',
            ),
            SizedBox(height: context.px(14)),
            _Row(
              children: [
                for (final host in _hosts)
                  _Tile(
                    icon: Icons.desktop_windows_outlined,
                    title: host.hostname,
                    note: _noteFor(host),
                    onSelect: _openSteamLink,
                  ),
                if (_hosts.isEmpty && !_scanning)
                  _Tile(
                    icon: Icons.refresh,
                    title: 'Нічого не знайшлося',
                    note: 'Steam має бути запущений · OK шукати',
                    onSelect: _scan,
                  ),
              ],
            ),

            SizedBox(height: context.px(24)),
            Text(
              'OK відкрити  ·  ⌫ назад',
              style: TextStyle(
                fontSize: context.sp(14),
                color: Nocturne.neutral700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The states that decide whether pressing this will get anywhere.
  static String _noteFor(SteamHost host) {
    if (!host.streamsGames) return 'стрімінг вимкнено в Steam';
    if (host.screenLocked) return 'екран заблоковано';
    return host.gamesRunning ? 'гра запущена' : 'готовий до стріму';
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.note});

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: context.sp(24),
            fontWeight: FontWeight.w500,
            color: Nocturne.text,
          ),
        ),
        SizedBox(height: context.px(6)),
        SizedBox(
          width: context.px(1000),
          child: Text(
            note,
            style: TextStyle(
              fontSize: context.sp(16),
              height: 1.4,
              color: Nocturne.neutral600,
            ),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      // Padding, a title and two lines of note come to just under 100, and a
      // font that measures taller than Roboto takes the rest. Counted rather
      // than eyeballed once already, and it overflowed by ten.
      height: context.px(116),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: children.length,
        separatorBuilder: (_, _) => SizedBox(width: context.px(16)),
        itemBuilder: (context, index) => children[index],
      ),
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.note,
    required this.onSelect,
    this.autofocus = false,
  });

  final IconData icon;
  final String title;
  final String note;
  final VoidCallback onSelect;
  final bool autofocus;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focusable(
      autofocus: widget.autofocus,
      scaleOnFocus: 1.03,
      onSelect: widget.onSelect,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) revealOnFocus(context, alignment: 0.3);
      },
      child: Container(
        width: context.px(320),
        padding: EdgeInsets.all(context.px(18)),
        decoration: BoxDecoration(
          color: _focused ? context.accentTint : context.surface,
          borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
        ),
        child: Row(
          children: [
            Icon(
              widget.icon,
              size: context.px(28),
              color: _focused ? context.accent : Nocturne.neutral500,
            ),
            SizedBox(width: context.px(16)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(19),
                      color: Nocturne.text,
                    ),
                  ),
                  SizedBox(height: context.px(4)),
                  Text(
                    widget.note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(14),
                      color: Nocturne.neutral600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
