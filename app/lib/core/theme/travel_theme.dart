import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Clean White base + Olive Green primary controls.
/// Status messages always use a pure white background with solid green (success)
/// or red (failure) text.
class TravelTheme {
  TravelTheme._();

  static const Color paper = Color(0xFFFFFFFF);     // Pure white base
  static const Color surface = Color(0xFFF6F7F4);   // Subtle soft surface
  static const Color ink = Color(0xFF1A1C18);       // Crisp dark ink
  static const Color inkMuted = Color(0xFF5F655A);
  static const Color line = Color(0xFFE5E8E0);
  static const Color accent = Color(0xFF556B2F);    // Olive green buttons & controls
  static const Color danger = Color(0xFFC62828);    // Solid red text/errors
  static const Color ok = Color(0xFF1B8A3D);        // Solid green text for success
  static const Color viewerBg = Color(0xFF000000);
  static const Color warn = Color(0xFFB45309);

  static const Color darkPaper = Color(0xFF10130E);
  static const Color darkSurface = Color(0xFF1A1F17);
  static const Color darkInk = Color(0xFFECEFE9);
  static const Color darkInkMuted = Color(0xFF9EA697);
  static const Color darkLine = Color(0xFF283024);

  /// Standard status toast: white background + solid green (ok) or red (failure) text.
  static void showMessage(BuildContext context, String message, {bool ok = true}) {
    final fg = ok ? TravelTheme.ok : TravelTheme.danger;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: fg.withValues(alpha: 0.45), width: 1.2),
        ),
        content: Row(
          children: [
            Icon(ok ? Icons.check_circle_outline : Icons.error_outline, color: fg, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: paper,
      dividerColor: line,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        primary: accent,
        secondary: accent,
        error: danger,
        surface: paper,
        onSurface: ink,
      ),
    );
    final font = GoogleFonts.interTextTheme(base.textTheme);
    return base.copyWith(
      textTheme: font.copyWith(
        displaySmall: GoogleFonts.inter(fontSize: 28, fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.8),
        headlineMedium: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700, color: ink, letterSpacing: -0.4),
        titleLarge: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: ink, letterSpacing: -0.2),
        bodySmall: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w400, color: inkMuted),
      ),
    );
  }

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkPaper,
      dividerColor: darkLine,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.dark,
        primary: const Color(0xFF8AA857),
        secondary: const Color(0xFF8AA857),
        error: danger,
        surface: darkPaper,
        onSurface: darkInk,
      ),
    );
    final font = GoogleFonts.interTextTheme(base.textTheme);
    return base.copyWith(
      textTheme: font.copyWith(
        displaySmall: GoogleFonts.inter(fontSize: 28, fontWeight: FontWeight.w800, color: darkInk, letterSpacing: -0.8),
        headlineMedium: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700, color: darkInk, letterSpacing: -0.4),
        titleLarge: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: darkInk, letterSpacing: -0.2),
        bodySmall: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w400, color: darkInkMuted),
      ),
    );
  }
}
