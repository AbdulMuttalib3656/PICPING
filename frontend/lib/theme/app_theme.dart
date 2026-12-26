import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ─── PICPING Design System — Indigo & Coral Glassmorphism ────────────────────
///
/// Unified with the PICPING web workspace:
///   • Surfaces: soft lavender (#F6F5FF) → pure white elevated glass cards
///   • Primary:  indigo (#3B2FC9 / #4A3FE0)
///   • Coral:    vibrant coral (#FF6B5A) for accents, pings & CTAs
///   • Gold:     warm amber (#E8B84B) for verified / enrolled states
///   • Teal:     ice-teal (#22B8CF) for secondary actions
///
/// Typography: Plus Jakarta Sans (clean geometric sans matching PICPING Web).
class AppTheme {
  AppTheme._();

  // ── Surfaces (PICPING light lavender palette) ─────────────────────────────
  static const Color bgDeep    = Color(0xFFF6F5FF); // soft lavender canvas
  static const Color bgDark    = Color(0xFFFFFFFF); // elevated white panel
  static const Color bgCard    = Color(0xFFFFFFFF); // card surface
  static const Color bgElevate = Color(0xFFECEAFF); // tinted accent surface

  // ── Brand Colors ───────────────────────────────────────────────────────────
  static const Color primary      = Color(0xFF3B2FC9); // PICPING indigo
  static const Color primaryLight = Color(0xFF5B4FF0); // lifted indigo
  static const Color primaryDeep  = Color(0xFF2A1FA8); // deep indigo
  static const Color gold         = Color(0xFFD9941E); // warm amber (verified)
  static const Color coral        = Color(0xFFFF6B5A); // PICPING coral
  static const Color teal         = Color(0xFF1BA9BE); // secondary accent
  static const Color success      = Color(0xFF16A372); // emerald green
  static const Color error        = Color(0xFFDC4539); // warm coral-red

  // ── Text ───────────────────────────────────────────────────────────────────
  static const Color textPrimary   = Color(0xFF1E1A4D); // deep indigo ink
  static const Color textSecondary = Color(0xFF5B587E); // muted indigo-grey
  static const Color textMuted     = Color(0xFF7B7898); // subtle label

  // ── Glass ─────────────────────────────────────────────────────────────────
  static const Color glassLight  = Color(0xD9FFFFFF); // frosted white card
  static const Color glassMid    = Color(0xF0FFFFFF); // stronger white
  static const Color glassBorder = Color(0xFFE3E0F7); // subtle indigo border

  // Backwards-compatible aliases used across existing screens
  static const Color glassWhite   = glassLight;
  static const Color textMutedOld = textMuted;
  static const Color secondary    = teal;
  static const Color accent       = coral;

  // ── Gradients ──────────────────────────────────────────────────────────────
  static const LinearGradient bgGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFECE9FE), Color(0xFFF6F5FF), Color(0xFFFFEFEA)],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5146E6), Color(0xFF3B2FC9)],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF4B942), Color(0xFFD9941E)],
  );

  static const LinearGradient coralGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF8373), Color(0xFFFF6B5A)],
  );

  static const LinearGradient tealGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2CC4DA), Color(0xFF1BA9BE)],
  );

  // Backwards compat
  static const LinearGradient cyanGradient = tealGradient;
  static const LinearGradient pinkGradient = coralGradient;

  // ── Shadows / Glows ────────────────────────────────────────────────────────
  static List<BoxShadow> primaryGlow = [
    BoxShadow(
      color: primary.withValues(alpha: 0.28),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
    BoxShadow(
      color: primary.withValues(alpha: 0.10),
      blurRadius: 42,
      spreadRadius: 2,
    ),
  ];

  static List<BoxShadow> goldGlow = [
    BoxShadow(
      color: gold.withValues(alpha: 0.30),
      blurRadius: 22,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> coralGlow = [
    BoxShadow(
      color: coral.withValues(alpha: 0.32),
      blurRadius: 22,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> cyanGlow = [
    BoxShadow(
      color: teal.withValues(alpha: 0.26),
      blurRadius: 20,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> cardShadow = [
    BoxShadow(
      color: const Color(0xFF1E1A4D).withValues(alpha: 0.08),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
    BoxShadow(
      color: primary.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 2),
    ),
  ];

  // ── Border Radii ───────────────────────────────────────────────────────────
  static const BorderRadius radiusXs   = BorderRadius.all(Radius.circular(8));
  static const BorderRadius radiusSm   = BorderRadius.all(Radius.circular(12));
  static const BorderRadius radiusMd   = BorderRadius.all(Radius.circular(18));
  static const BorderRadius radiusLg   = BorderRadius.all(Radius.circular(24));
  static const BorderRadius radiusXl   = BorderRadius.all(Radius.circular(32));
  static const BorderRadius radiusFull = BorderRadius.all(Radius.circular(999));

  // ── Typography (Plus Jakarta Sans) ─────────────────────────────────────────
  static TextStyle get displayXl => GoogleFonts.plusJakartaSans(
        fontSize: 40,
        fontWeight: FontWeight.w800,
        color: textPrimary,
        letterSpacing: -1.4,
        height: 1.08,
      );

  static TextStyle get displayLg => GoogleFonts.plusJakartaSans(
        fontSize: 32,
        fontWeight: FontWeight.w800,
        color: primary,
        letterSpacing: -0.9,
        height: 1.12,
      );

  static TextStyle get displayMd => GoogleFonts.plusJakartaSans(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: textPrimary,
        letterSpacing: -0.5,
        height: 1.2,
      );

  static TextStyle get heading => GoogleFonts.plusJakartaSans(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: textPrimary,
        letterSpacing: -0.3,
      );

  static TextStyle get subheading => GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: textSecondary,
        height: 1.45,
      );

  static TextStyle get body => GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: textSecondary,
        height: 1.5,
      );

  static TextStyle get bodySmall => GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: textMuted,
        height: 1.4,
      );

  static TextStyle get label => GoogleFonts.plusJakartaSans(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: textPrimary,
        letterSpacing: 0.05,
      );

  static TextStyle get buttonText => GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        letterSpacing: 0.1,
      );

  static TextStyle get caption => GoogleFonts.plusJakartaSans(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: textMuted,
        letterSpacing: 0.3,
      );

  // ── Global ThemeData ───────────────────────────────────────────────────────
  static ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: bgDeep,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primary,
          brightness: Brightness.light,
          primary: primary,
          secondary: coral,
          tertiary: gold,
          surface: bgCard,
          error: error,
          onPrimary: Colors.white,
          onSecondary: Colors.white,
          onSurface: textPrimary,
        ),
        textTheme: GoogleFonts.plusJakartaSansTextTheme(ThemeData.light().textTheme),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
          iconTheme: const IconThemeData(color: primary),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape: const RoundedRectangleBorder(borderRadius: radiusMd),
            elevation: 0,
            textStyle: GoogleFonts.plusJakartaSans(
                fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: primary,
            side: const BorderSide(color: glassBorder, width: 1.5),
            backgroundColor: Colors.white.withValues(alpha: 0.85),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape: const RoundedRectangleBorder(borderRadius: radiusMd),
            textStyle: GoogleFonts.plusJakartaSans(
                fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          labelStyle: GoogleFonts.plusJakartaSans(color: textSecondary, fontSize: 14),
          hintStyle: GoogleFonts.plusJakartaSans(color: textMuted, fontSize: 14),
          border: const OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: glassBorder),
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: glassBorder),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: primary, width: 1.6),
          ),
          errorBorder: const OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: error),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        ),
        cardTheme: CardThemeData(
          color: bgCard,
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: radiusMd,
            side: BorderSide(color: glassBorder),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: textPrimary,
          contentTextStyle:
              GoogleFonts.plusJakartaSans(color: Colors.white, fontSize: 13),
          shape: const RoundedRectangleBorder(borderRadius: radiusSm),
          behavior: SnackBarBehavior.floating,
        ),
        dividerTheme:
            const DividerThemeData(color: glassBorder, space: 1, thickness: 1),
        iconTheme: const IconThemeData(color: textSecondary),
      );

  /// Alias retained for compatibility with main.dart / older references.
  static ThemeData get darkTheme => lightTheme;

  // ── Shared Widget Helpers ──────────────────────────────────────────────────

  /// Standard gradient background scaffold — use for all screens.
  static Widget gradientBackground({required Widget child}) => Container(
        decoration: const BoxDecoration(gradient: bgGradient),
        child: child,
      );

  /// Frosted glass card matching PICPING Web depth layer.
  static BoxDecoration glassCard({
    Color? borderColor,
    BorderRadius? radius,
    List<BoxShadow>? shadows,
  }) =>
      BoxDecoration(
        color: glassLight,
        borderRadius: radius ?? radiusMd,
        border: Border.all(color: borderColor ?? Colors.white, width: 1.2),
        boxShadow: shadows ?? cardShadow,
      );
}
