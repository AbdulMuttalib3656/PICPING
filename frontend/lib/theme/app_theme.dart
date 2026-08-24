import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ─── FaceLinkAI Design System v2 — "Living Archive" ──────────────────────────
///
/// Identity: Faces and memories are precious, private, and worth protecting.
/// The palette moves from generic glassmorphism → deep, warm, and luminous.
///
/// Color system:
///   • Backgrounds: pure black → deep plum (midnight warmth, not cold dark)
///   • Primary:     lavender-violet (luminous, trusting, tech-forward)
///   • Gold accent:  warm amber (verified / matched state — precious)
///   • Coral:        energetic red-orange (action / sharing / CTA)
///   • Glass:        ultra-subtle white overlay with warm tint
///
/// Typography:
///   • Display: Fraunces (variable serif, optical size-aware, distinctive)
///   • Body/UI: DM Sans (clean geometric sans, legible at all sizes)
class AppTheme {
  AppTheme._();

  // ── Backgrounds ────────────────────────────────────────────────────────────
  static const Color bgDeep    = Color(0xFF060408); // near-black with warm plum
  static const Color bgDark    = Color(0xFF0E0912); // deep plum-black
  static const Color bgCard    = Color(0xFF160F1E); // elevated card surface
  static const Color bgElevate = Color(0xFF1E1628); // modal / overlay surface

  // ── Brand Colors ───────────────────────────────────────────────────────────
  static const Color primary      = Color(0xFFC084FC); // lavender-violet
  static const Color primaryLight = Color(0xFFD8B4FE); // soft lavender
  static const Color primaryDeep  = Color(0xFF7C3AED); // deep violet (press/active)
  static const Color gold         = Color(0xFFE8B84B); // warm amber (matched/verified)
  static const Color coral        = Color(0xFFFF6B6B); // coral-red (action/share)
  static const Color teal         = Color(0xFF22D3EE); // ice-teal (secondary info)
  static const Color success      = Color(0xFF34D399); // emerald green
  static const Color error        = Color(0xFFF87171); // warm red

  // ── Text ───────────────────────────────────────────────────────────────────
  static const Color textPrimary   = Color(0xFFFAF8FF); // near-white (warm tint)
  static const Color textSecondary = Color(0xFF9E96B8); // muted purple-grey
  static const Color textMuted     = Color(0xFF524D6A); // subtle / disabled

  // ── Glass ─────────────────────────────────────────────────────────────────
  static const Color glassLight  = Color(0x10FFFFFF); // 6% white
  static const Color glassMid    = Color(0x18FFFFFF); // 9% white
  static const Color glassBorder = Color(0x20C084FC); // violet-tinted border

  // Keep backwards-compatible aliases used in older widgets
  static const Color glassWhite  = glassLight;
  static const Color textMutedOld = textMuted;
  static const Color secondary   = teal;
  static const Color accent      = coral;

  // ── Gradients ──────────────────────────────────────────────────────────────
  static const LinearGradient bgGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF060408), Color(0xFF0E0912), Color(0xFF180E24)],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFC084FC), Color(0xFF7C3AED)],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE8B84B), Color(0xFFD97706)],
  );

  static const LinearGradient coralGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF6B6B), Color(0xFFE53E3E)],
  );

  static const LinearGradient tealGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF22D3EE), Color(0xFF0891B2)],
  );

  // Backwards compat
  static const LinearGradient cyanGradient  = tealGradient;
  static const LinearGradient pinkGradient  = coralGradient;

  // ── Shadows / Glows ────────────────────────────────────────────────────────
  static List<BoxShadow> primaryGlow = [
    BoxShadow(color: primary.withOpacity(0.35), blurRadius: 28, spreadRadius: 0),
    BoxShadow(color: primary.withOpacity(0.12), blurRadius: 60, spreadRadius: 4),
  ];

  static List<BoxShadow> goldGlow = [
    BoxShadow(color: gold.withOpacity(0.45), blurRadius: 24, spreadRadius: 0),
    BoxShadow(color: gold.withOpacity(0.15), blurRadius: 48, spreadRadius: 4),
  ];

  static List<BoxShadow> coralGlow = [
    BoxShadow(color: coral.withOpacity(0.4), blurRadius: 24, spreadRadius: 0),
    BoxShadow(color: coral.withOpacity(0.12), blurRadius: 48, spreadRadius: 4),
  ];

  static List<BoxShadow> cyanGlow = [
    BoxShadow(color: teal.withOpacity(0.35), blurRadius: 24, spreadRadius: 0),
    BoxShadow(color: teal.withOpacity(0.12), blurRadius: 48, spreadRadius: 4),
  ];

  static List<BoxShadow> cardShadow = [
    BoxShadow(
        color: Colors.black.withOpacity(0.6),
        blurRadius: 24,
        offset: const Offset(0, 8)),
    BoxShadow(
        color: primary.withOpacity(0.06),
        blurRadius: 40,
        spreadRadius: 0),
  ];

  // ── Border Radii ───────────────────────────────────────────────────────────
  static const BorderRadius radiusXs = BorderRadius.all(Radius.circular(8));
  static const BorderRadius radiusSm = BorderRadius.all(Radius.circular(12));
  static const BorderRadius radiusMd = BorderRadius.all(Radius.circular(18));
  static const BorderRadius radiusLg = BorderRadius.all(Radius.circular(24));
  static const BorderRadius radiusXl = BorderRadius.all(Radius.circular(32));
  static const BorderRadius radiusFull = BorderRadius.all(Radius.circular(999));

  // ── Typography ─────────────────────────────────────────────────────────────
  // Display: Fraunces (serif, optical size-aware, memorable)
  static TextStyle get displayXl => GoogleFonts.fraunces(
        fontSize: 40,
        fontWeight: FontWeight.w700,
        color: textPrimary,
        letterSpacing: -1.0,
        height: 1.1,
      );

  static TextStyle get displayLg => GoogleFonts.fraunces(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        color: textPrimary,
        letterSpacing: -0.5,
        height: 1.15,
      );

  static TextStyle get displayMd => GoogleFonts.fraunces(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        color: textPrimary,
        letterSpacing: -0.3,
        height: 1.2,
      );

  // UI: DM Sans (geometric sans, clean at all sizes)
  static TextStyle get heading => GoogleFonts.dmSans(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: textPrimary,
        letterSpacing: -0.2,
      );

  static TextStyle get subheading => GoogleFonts.dmSans(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: textSecondary,
      );

  static TextStyle get body => GoogleFonts.dmSans(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: textSecondary,
        height: 1.5,
      );

  static TextStyle get bodySmall => GoogleFonts.dmSans(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: textMuted,
        height: 1.4,
      );

  static TextStyle get label => GoogleFonts.dmSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: textPrimary,
        letterSpacing: 0.1,
      );

  static TextStyle get buttonText => GoogleFonts.dmSans(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        letterSpacing: 0.2,
      );

  static TextStyle get caption => GoogleFonts.dmSans(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: textMuted,
        letterSpacing: 0.3,
      );

  // ── Global ThemeData ───────────────────────────────────────────────────────
  static ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bgDeep,
        colorScheme: const ColorScheme.dark(
          primary: primary,
          secondary: teal,
          tertiary: gold,
          surface: bgCard,
          error: error,
          onPrimary: Colors.white,
          onSecondary: Colors.white,
          onSurface: textPrimary,
        ),
        textTheme: GoogleFonts.dmSansTextTheme(ThemeData.dark().textTheme),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: GoogleFonts.dmSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
          iconTheme: const IconThemeData(color: textPrimary),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape:
                const RoundedRectangleBorder(borderRadius: radiusMd),
            elevation: 0,
            textStyle: GoogleFonts.dmSans(
                fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: primary,
            side: const BorderSide(color: primary, width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape:
                const RoundedRectangleBorder(borderRadius: radiusMd),
            textStyle: GoogleFonts.dmSans(
                fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: glassLight,
          labelStyle: GoogleFonts.dmSans(color: textSecondary, fontSize: 14),
          hintStyle: GoogleFonts.dmSans(color: textMuted, fontSize: 14),
          border: const OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: glassBorder),
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: glassBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: radiusMd,
            borderSide: BorderSide(color: primary.withOpacity(0.8), width: 1.5),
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
          backgroundColor: bgElevate,
          contentTextStyle:
              GoogleFonts.dmSans(color: textPrimary, fontSize: 13),
          shape: const RoundedRectangleBorder(borderRadius: radiusSm),
          behavior: SnackBarBehavior.floating,
        ),
        dividerTheme:
            const DividerThemeData(color: glassBorder, space: 1, thickness: 1),
        iconTheme: const IconThemeData(color: textSecondary),
      );

  // ── Shared Widget Helpers ──────────────────────────────────────────────────

  /// Standard gradient background scaffold — use for all screens.
  static Widget gradientBackground({required Widget child}) => Container(
        decoration: const BoxDecoration(gradient: bgGradient),
        child: child,
      );

  /// A glass card with optional gradient border.
  static BoxDecoration glassCard({
    Color? borderColor,
    BorderRadius? radius,
    List<BoxShadow>? shadows,
  }) =>
      BoxDecoration(
        color: glassLight,
        borderRadius: radius ?? radiusMd,
        border: Border.all(color: borderColor ?? glassBorder, width: 1),
        boxShadow: shadows ?? cardShadow,
      );
}
