import 'package:flutter/material.dart';

abstract final class CiclaColors {
  static const background = Color(0xFFFFF8F7);
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFF9B3D57);
  static const rose = Color(0xFFD97E8E);
  static const blush = Color(0xFFF2C2CB);
  static const softRose = Color(0xFFFBE8ED);
  static const text = Color(0xFF590202);
  static const muted = Color(0xFF765963);
  static const menstruation = Color(0xFF8C0303);
  static const error = Color(0xFFD91604);
  static const success = Color(0xFF38665A);
  static const border = Color(0xFFE7D5D9);
}

ThemeData buildCiclaTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: CiclaColors.primary,
        surface: CiclaColors.surface,
      ).copyWith(
        primary: CiclaColors.primary,
        onPrimary: CiclaColors.surface,
        primaryContainer: CiclaColors.blush,
        onPrimaryContainer: CiclaColors.text,
        secondary: CiclaColors.rose,
        onSecondary: CiclaColors.text,
        secondaryContainer: CiclaColors.softRose,
        onSecondaryContainer: CiclaColors.text,
        tertiary: CiclaColors.success,
        onTertiary: CiclaColors.surface,
        tertiaryContainer: CiclaColors.surface,
        onTertiaryContainer: CiclaColors.success,
        error: CiclaColors.error,
        onError: CiclaColors.surface,
        errorContainer: CiclaColors.softRose,
        onErrorContainer: CiclaColors.menstruation,
        onSurface: CiclaColors.text,
        onSurfaceVariant: CiclaColors.muted,
        surfaceContainerLowest: CiclaColors.surface,
        surfaceContainerLow: CiclaColors.background,
        surfaceContainer: CiclaColors.softRose,
        surfaceContainerHigh: CiclaColors.softRose,
        surfaceContainerHighest: CiclaColors.blush,
        surfaceDim: CiclaColors.softRose,
        surfaceBright: CiclaColors.surface,
        surfaceTint: Colors.transparent,
        outline: CiclaColors.border,
        outlineVariant: CiclaColors.border,
        inverseSurface: CiclaColors.text,
        onInverseSurface: CiclaColors.surface,
        inversePrimary: CiclaColors.rose,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: CiclaColors.background,
    dividerColor: CiclaColors.border,
    iconTheme: const IconThemeData(color: CiclaColors.text),
    textTheme: ThemeData.light().textTheme.apply(
      bodyColor: CiclaColors.text,
      displayColor: CiclaColors.text,
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      backgroundColor: CiclaColors.background,
      foregroundColor: CiclaColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CiclaColors.primary,
        foregroundColor: CiclaColors.surface,
        minimumSize: const Size(double.infinity, 56),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: CiclaColors.primary,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        side: const BorderSide(color: CiclaColors.primary),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CiclaColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      helperMaxLines: 3,
      errorMaxLines: 3,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: CiclaColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: CiclaColors.primary, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: CiclaColors.text,
      contentTextStyle: const TextStyle(
        color: CiclaColors.surface,
        height: 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: CiclaColors.background,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
  );
}

const editorialStyle = TextStyle(
  fontFamily: 'Georgia',
  fontFamilyFallback: ['Times New Roman', 'serif'],
  color: CiclaColors.text,
  fontWeight: FontWeight.w400,
);
