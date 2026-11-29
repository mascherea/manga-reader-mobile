import 'package:flutter/material.dart';

/// App-wide dark theme constants matching the desktop app.
class AppTheme {
  AppTheme._();

  static const Color bg = Color(0xFF0D0D0D);
  static const Color bgBar = Color(0xFF161620);
  static const Color bgCtrl = Color(0xFF1E1E2E);
  static const Color bgCard = Color(0xFF1A1A28);
  static const Color border = Color(0xFF2A2A3D);
  static const Color fg = Color(0xFFE0E0E0);
  static const Color fgMuted = Color(0xFFA0A0B0);
  static const Color accent = Color(0xFF6C63FF);
  static const Color danger = Color(0xFFC94A4A);

  static ThemeData get darkTheme => ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: accent,
          surface: bgBar,
          error: danger,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bgBar,
          foregroundColor: fg,
          elevation: 0,
        ),
        cardTheme: const CardThemeData(
          color: bgCard,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            side: BorderSide(color: border, width: 1),
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: accent,
          foregroundColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: bgCtrl,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: accent, width: 2),
          ),
          labelStyle: const TextStyle(color: fgMuted),
          hintStyle: const TextStyle(color: fgMuted),
        ),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: fg),
          bodyMedium: TextStyle(color: fg),
          bodySmall: TextStyle(color: fgMuted),
          titleLarge: TextStyle(color: fg, fontWeight: FontWeight.bold),
        ),
        dialogTheme: const DialogThemeData(backgroundColor: bgBar),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: bgCtrl,
          contentTextStyle: TextStyle(color: fg),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: accent,
          linearTrackColor: bgCtrl,
        ),
      );
}
