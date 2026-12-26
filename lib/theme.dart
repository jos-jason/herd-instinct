import 'package:flutter/material.dart';

class HerdColors {
  static const ink = Color(0xFF111111);
  static const paper = Color(0xFFFFFFFF);
  static const grass = Color(0xFF9FD18B); // light grass green
  static const sky = Color(0xFF8EC5EA); // sky blue accent
  static const thistle = Color(0xFFB79BD0); // thistle purple accent
  static const mist = Color(0xFFF2F2F0);
}

ThemeData herdTheme() {
  final base =
      ColorScheme.fromSeed(
        seedColor: HerdColors.grass,
        brightness: Brightness.light,
      ).copyWith(
        primary: HerdColors.ink,
        onPrimary: HerdColors.paper,
        secondary: HerdColors.grass,
        surface: HerdColors.paper,
        onSurface: HerdColors.ink,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: base,
    scaffoldBackgroundColor: HerdColors.paper,
    appBarTheme: const AppBarTheme(
      backgroundColor: HerdColors.paper,
      foregroundColor: HerdColors.ink,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HerdColors.ink,
        foregroundColor: HerdColors.paper,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HerdColors.mist,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
