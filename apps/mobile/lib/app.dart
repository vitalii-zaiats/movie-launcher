import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:kinostrain_api_http/kinostrain_api_http.dart';

import 'shell.dart';
import 'theme/app_theme.dart';

/// Owns the API client for the lifetime of the process and hands it to the
/// widget tree, where cubits pick it up with `context.read<KinostrainApi>()`.
class MobileApp extends StatefulWidget {
  const MobileApp({super.key});

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> {
  // The transport is chosen here, at the edge of the app — the client itself
  // and every cubit stay independent of which HTTP library is in use.
  late final KinostrainApi _api = KinostrainApi(transport: HttpTransport());

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<KinostrainApi>.value(
      value: _api,
      child: MaterialApp(
        title: 'Kinostrain',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        locale: const Locale('uk'),
        supportedLocales: const [Locale('uk'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AppShell(),
      ),
    );
  }
}
