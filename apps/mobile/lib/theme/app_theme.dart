import 'package:flutter/material.dart';

/// Dark-only Material 3 theme — posters and backdrops carry the colour, the
/// chrome stays out of their way.
abstract final class AppTheme {
  static const _seed = Color(0xFFE0344B);
  static const surface = Color(0xFF0E1013);
  static const elevated = Color(0xFF181B20);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    ).copyWith(surface: surface);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: elevated,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primary.withValues(alpha: 0.18),
      ),
      chipTheme: const ChipThemeData(showCheckmark: false),
      cardTheme: const CardThemeData(color: elevated, elevation: 0),
      dividerTheme: DividerThemeData(
        color: Colors.white.withValues(alpha: 0.06),
      ),
    );
  }
}
