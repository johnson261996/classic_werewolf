import 'package:flutter/material.dart';

class AppTheme {
  static const background = Color(0xFF10131F);
  static const surface = Color(0xFF20263A);
  static const muted = Color(0xFF9AA3B5);
  static const accent = Color(0xFFFFC96B);
  static const dayBlue = Color(0xFF78C9F2);
  static const nightIndigo = Color(0xFF9E8DFF);

  static final dark = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      secondary: dayBlue,
      surface: surface,
      error: Color(0xFFE47777),
    ),
    useMaterial3: true,
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      elevation: 0,
      centerTitle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      hintStyle: const TextStyle(color: muted),
    ),
  );
}
