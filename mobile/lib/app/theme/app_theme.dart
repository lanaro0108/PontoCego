import 'package:flutter/material.dart';

abstract final class Brand {
  static const purple = Color(0xFF5421EB),
      navy = Color(0xFF0B1630),
      lavender = Color(0xFF9B83F5),
      background = Color(0xFFF7F7FC);
  // Darkened muted color (#52586B) guarantees >= 6.4:1 WCAG AA/AAA contrast on light surfaces.
  static const muted = Color(0xFF52586B),
      mutedHighContrast = Color(0xFF1E2438),
      line = Color(0xFFE0E2EE);
}

Color mutedTextColor(BuildContext context) {
  final isHighContrast =
      MediaQuery.highContrastOf(context) ||
      Theme.of(context).colorScheme.outline == Brand.navy;
  return isHighContrast ? Brand.mutedHighContrast : Brand.muted;
}

ThemeData appTheme({bool highContrast = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.purple,
    primary: highContrast ? const Color(0xFF3E12C9) : Brand.purple,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: Brand.navy,
    outline: highContrast ? Brand.navy : Brand.line,
    error: const Color(0xFFAD2034),
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'PlusJakartaSans',
    scaffoldBackgroundColor: Brand.background,
  );
  final borderColor = highContrast ? Brand.navy : Brand.line;
  final borderWidth = highContrast ? 1.8 : 1.0;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: borderColor, width: borderWidth),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: Brand.navy,
      displayColor: Brand.navy,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.background,
      foregroundColor: Brand.navy,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: Brand.navy,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(
          color: scheme.primary,
          width: highContrast ? 2.6 : 2.0,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      errorMaxLines: 3,
      labelStyle: TextStyle(
        color: highContrast ? Brand.mutedHighContrast : Brand.muted,
      ),
      floatingLabelStyle: TextStyle(
        color: scheme.primary,
        fontWeight: FontWeight.w600,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        textStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        side: BorderSide(color: borderColor, width: borderWidth),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: const Color(0xFFECE5FF),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : (highContrast ? Brand.navy : Brand.muted),
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: borderColor, width: borderWidth),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dividerTheme: DividerThemeData(color: borderColor, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Brand.navy,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
