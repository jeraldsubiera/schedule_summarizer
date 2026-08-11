import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum ShuttleThemeMode {
  cyber,
  dark,
  plain,
  contrast,
}

class ShuttleTheme {
  static final ValueNotifier<ShuttleThemeMode> themeNotifier =
      ValueNotifier<ShuttleThemeMode>(ShuttleThemeMode.cyber);

  static ShuttleThemeMode get currentMode => themeNotifier.value;
  static set currentMode(ShuttleThemeMode mode) => themeNotifier.value = mode;

  // Glow Color Palette (Inspired by Slay or Sashay poster)
  static Color get neonPink {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFFF1A75);
      case ShuttleThemeMode.dark:
        return const Color(0xFF3B82F6); // Clean blue
      case ShuttleThemeMode.plain:
        return const Color(0xFFD97706); // Amber
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFF00); // Stark Yellow
    }
  }

  static Color get neonTeal {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF00E5FF);
      case ShuttleThemeMode.dark:
        return const Color(0xFF10B981); // Emerald green
      case ShuttleThemeMode.plain:
        return const Color(0xFF2563EB); // Royal blue
      case ShuttleThemeMode.contrast:
        return const Color(0xFF00FFFF); // Stark Cyan
    }
  }

  static Color get neonYellow {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFFFB700);
      case ShuttleThemeMode.dark:
        return const Color(0xFFF59E0B); // Amber
      case ShuttleThemeMode.plain:
        return const Color(0xFF059669); // Forest green
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF); // Stark White
    }
  }
  
  // Theme Color System
  static Color get primary => neonPink;
  static Color get primaryContainer {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return neonTeal;
      case ShuttleThemeMode.dark:
        return const Color(0xFF1E293B);
      case ShuttleThemeMode.plain:
        return const Color(0xFFDBEAFE);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get secondary {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF94A3B8);
      case ShuttleThemeMode.dark:
        return const Color(0xFF94A3B8);
      case ShuttleThemeMode.plain:
        return const Color(0xFF4B5563);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get secondaryContainer {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF1E293B);
      case ShuttleThemeMode.dark:
        return const Color(0xFF334155);
      case ShuttleThemeMode.plain:
        return const Color(0xFFF3F4F6);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get tertiary => neonYellow;
  
  // Backgrounds (Translucent Glass / Deep Obsidian)
  static Color get background {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF06070C);
      case ShuttleThemeMode.dark:
        return const Color(0xFF0F172A);
      case ShuttleThemeMode.plain:
        return const Color(0xFFF9FAFB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surface {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF0F111A);
      case ShuttleThemeMode.dark:
        return const Color(0xFF1E293B);
      case ShuttleThemeMode.plain:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceBright {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF161926);
      case ShuttleThemeMode.dark:
        return const Color(0xFF334155);
      case ShuttleThemeMode.plain:
        return const Color(0xFFF3F4F6);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceDim {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF08090E);
      case ShuttleThemeMode.dark:
        return const Color(0xFF0B0F19);
      case ShuttleThemeMode.plain:
        return const Color(0xFFE5E7EB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceContainerLowest {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF121420);
      case ShuttleThemeMode.dark:
        return const Color(0xFF1E293B);
      case ShuttleThemeMode.plain:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceContainerLow {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF1B1E2E);
      case ShuttleThemeMode.dark:
        return const Color(0xFF1E293B);
      case ShuttleThemeMode.plain:
        return const Color(0xFFF9FAFB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceContainer {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF24293F);
      case ShuttleThemeMode.dark:
        return const Color(0xFF334155);
      case ShuttleThemeMode.plain:
        return const Color(0xFFF3F4F6);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceContainerHigh {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF2D334F);
      case ShuttleThemeMode.dark:
        return const Color(0xFF475569);
      case ShuttleThemeMode.plain:
        return const Color(0xFFE5E7EB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get surfaceContainerHighest {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF3B4366);
      case ShuttleThemeMode.dark:
        return const Color(0xFF64748B);
      case ShuttleThemeMode.plain:
        return const Color(0xFFD1D5DB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  // On-Colors
  static Color get onPrimary {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.dark:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.plain:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get onPrimaryContainer {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF06070C);
      case ShuttleThemeMode.dark:
        return const Color(0xFFF1F5F9);
      case ShuttleThemeMode.plain:
        return const Color(0xFF1E3A8A);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get onSecondary {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF06070C);
      case ShuttleThemeMode.dark:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.plain:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get onSecondaryContainer {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFF1F5F9);
      case ShuttleThemeMode.dark:
        return const Color(0xFFF1F5F9);
      case ShuttleThemeMode.plain:
        return const Color(0xFF111827);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get onTertiary {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF06070C);
      case ShuttleThemeMode.dark:
        return const Color(0xFF0F172A);
      case ShuttleThemeMode.plain:
        return const Color(0xFFFFFFFF);
      case ShuttleThemeMode.contrast:
        return const Color(0xFF000000);
    }
  }

  static Color get onBackground {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFF8FAFC);
      case ShuttleThemeMode.dark:
        return const Color(0xFFF8FAFC);
      case ShuttleThemeMode.plain:
        return const Color(0xFF111827);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get onSurface {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFF8FAFC);
      case ShuttleThemeMode.dark:
        return const Color(0xFFF8FAFC);
      case ShuttleThemeMode.plain:
        return const Color(0xFF111827);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get onSurfaceVariant {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF94A3B8);
      case ShuttleThemeMode.dark:
        return const Color(0xFF94A3B8);
      case ShuttleThemeMode.plain:
        return const Color(0xFF4B5563);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get onSecondaryFixed {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFFF8FAFC);
      case ShuttleThemeMode.dark:
        return const Color(0xFFF8FAFC);
      case ShuttleThemeMode.plain:
        return const Color(0xFF111827);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  // Borders & Glow Accents
  static Color get outline {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0xFF334155);
      case ShuttleThemeMode.dark:
        return const Color(0xFF475569);
      case ShuttleThemeMode.plain:
        return const Color(0xFFD1D5DB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  static Color get outlineVariant {
    switch (currentMode) {
      case ShuttleThemeMode.cyber:
        return const Color(0x3300E5FF);
      case ShuttleThemeMode.dark:
        return const Color(0x333B82F6);
      case ShuttleThemeMode.plain:
        return const Color(0xFFE5E7EB);
      case ShuttleThemeMode.contrast:
        return const Color(0xFFFFFFFF);
    }
  }

  // Spacing Units
  static const double baseSpacing = 4.0;
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
  static const double gutter = 16.0;
  static const double marginMobile = 16.0;
  static const double marginDesktop = 48.0;

  // BorderRadius
  static const double radiusSmall = 6.0;
  static const double radiusDefault = 12.0;
  static const double radiusLarge = 16.0;
  static const double radiusXLarge = 24.0;
  static const double radiusFull = 9999.0;

  // Typography (Inter with bold, neon-ready contrast)
  static TextStyle get headlineLg => GoogleFonts.inter(
        fontSize: 32,
        fontWeight: FontWeight.w900,
        height: 40 / 32,
        letterSpacing: -0.02 * 32,
        color: onBackground,
      );

  static TextStyle get headlineLgMobile => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w900,
        height: 32 / 24,
        letterSpacing: -0.01 * 24,
        color: onBackground,
      );

  static TextStyle get headlineMd => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        height: 28 / 20,
        color: neonTeal,
      );

  static TextStyle get headlineSm => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 24 / 16,
        color: neonPink,
      );

  static TextStyle get bodyLg => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 24 / 16,
        color: onBackground,
      );

  static TextStyle get bodyMd => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: onBackground,
      );

  static TextStyle get bodySm => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
        color: onSurfaceVariant,
      );

  static TextStyle get labelCaps => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        height: 16 / 11,
        letterSpacing: 0.08 * 11,
        color: neonYellow,
      );

  // Theme definition
  static ThemeData get lightThemeData {
    final bool isPlain = currentMode == ShuttleThemeMode.plain;
    return ThemeData(
      useMaterial3: true,
      brightness: isPlain ? Brightness.light : Brightness.dark,
      colorScheme: ColorScheme(
        brightness: isPlain ? Brightness.light : Brightness.dark,
        primary: primary,
        onPrimary: onPrimary,
        secondary: secondary,
        onSecondary: onSecondary,
        error: Colors.red,
        onError: Colors.white,
        surface: surface,
        onSurface: onSurface,
        primaryContainer: primaryContainer,
        secondaryContainer: secondaryContainer,
        outline: outline,
        outlineVariant: outlineVariant,
      ),
      scaffoldBackgroundColor: background,
      textTheme: TextTheme(
        headlineLarge: headlineLg,
        headlineMedium: headlineMd,
        headlineSmall: headlineSm,
        bodyLarge: bodyLg,
        bodyMedium: bodyMd,
        bodySmall: bodySm,
      ),
      fontFamily: 'Inter',
    );
  }
}
