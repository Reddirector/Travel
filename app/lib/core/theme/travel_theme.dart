import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Editorial warm archival theme matching the verified Travel prototype.
class TravelTheme {
  TravelTheme._();

  static const Color paper = Color(0xFFF6F3ED);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF171614);
  static const Color inkMuted = Color(0xFF656058);
  static const Color line = Color(0x1A171614);
  static const Color accent = Color(0xFFA63D2B);
  static const Color viewerBg = Color(0xFF0B0B0D);
  static const Color ok = Color(0xFF1F6D4C);
  static const Color warn = Color(0xFF9A5C14);

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        primary: accent,
        surface: surface,
        onSurface: ink,
      ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.interTextTheme(base.textTheme).copyWith(
        displaySmall: GoogleFonts.newsreader(
          fontSize: 32,
          fontWeight: FontWeight.w600,
          color: ink,
          letterSpacing: -0.4,
        ),
        headlineMedium: GoogleFonts.newsreader(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          color: ink,
          height: 1.1,
        ),
        titleLarge: GoogleFonts.newsreader(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
      ),
    );
  }
}
