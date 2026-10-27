import 'package:flutter/material.dart';

abstract final class CiclaColors {
  static const background = Color(0xFFFFFCFD);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFFFF3F6);
  static const primary = Color(0xFFD6336C);
  static const primaryStrong = Color(0xFFA8204F);
  static const rose = Color(0xFFE46A97);
  static const blush = Color(0xFFF8C9D8);
  static const softRose = Color(0xFFFCE4EC);
  static const lilac = Color(0xFF7A4FC2);
  static const lilacSoft = Color(0xFFEFE6FB);
  static const text = Color(0xFF2B2027);
  static const muted = Color(0xFF6E5F67);
  static const menstruation = Color(0xFFC81E3A);
  static const menstruationSoft = Color(0xFFFBE1E6);
  static const error = Color(0xFFB3261E);
  static const errorSoft = Color(0xFFFDECEA);
  static const onErrorSoft = Color(0xFF8C1D18);
  static const success = Color(0xFF2E7D5B);
  static const border = Color(0xFFF0E3E8);
  static const borderStrong = Color(0xFFF6D3DF);

  // Decorative only: aura blobs never carry text.
  static const auraPink = Color(0xFFFF8FB1);
  static const auraLilac = Color(0xFFC9A7F5);
  static const auraPeach = Color(0xFFFFC2A8);
}

abstract final class CiclaSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

abstract final class CiclaRadius {
  static const sm = 12.0;
  static const md = 20.0;
  static const lg = 28.0;
  static const pill = 999.0;
}

abstract final class CiclaShadows {
  static const card = [
    BoxShadow(color: Color(0x1AD6336C), blurRadius: 30, offset: Offset(0, 10)),
    BoxShadow(color: Color(0x0F2B2027), blurRadius: 3, offset: Offset(0, 1)),
  ];
}

const ciclaFontFamily = 'Manrope';

/// Body styles of the new type scale, for redesigned screens.
abstract final class CiclaText {
  static const body = TextStyle(
    fontFamily: ciclaFontFamily,
    fontSize: 15,
    height: 1.5,
    color: CiclaColors.text,
  );
  static const secondary = TextStyle(
    fontFamily: ciclaFontFamily,
    fontSize: 13,
    height: 1.45,
    fontWeight: FontWeight.w500,
    color: CiclaColors.muted,
  );
  static const label = TextStyle(
    fontFamily: ciclaFontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: CiclaColors.text,
  );
}

TextTheme _ciclaTextTheme() =>
    const TextTheme(
      displayLarge: TextStyle(
        fontSize: 56,
        height: 1,
        fontWeight: FontWeight.w300,
        letterSpacing: -1.5,
      ),
      headlineMedium: TextStyle(
        fontSize: 30,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      titleLarge: TextStyle(
        fontSize: 22,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      // Implicit roles (Text, fields, buttons, list tiles) keep Material's
      // sizes until each screen is redesigned; new screens use CiclaText.
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
      bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
      bodySmall: TextStyle(
        fontSize: 13,
        height: 1.45,
        fontWeight: FontWeight.w500,
        color: CiclaColors.muted,
      ),
      labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      labelSmall: TextStyle(
        fontSize: 12,
        height: 1.3,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
      ),
    ).apply(
      fontFamily: ciclaFontFamily,
      bodyColor: CiclaColors.text,
      displayColor: CiclaColors.text,
    );

ThemeData buildCiclaTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: CiclaColors.primary,
        surface: CiclaColors.surface,
      ).copyWith(
        primary: CiclaColors.primary,
        onPrimary: CiclaColors.surface,
        primaryContainer: CiclaColors.softRose,
        onPrimaryContainer: CiclaColors.primaryStrong,
        secondary: CiclaColors.lilac,
        onSecondary: CiclaColors.surface,
        secondaryContainer: CiclaColors.lilacSoft,
        onSecondaryContainer: CiclaColors.text,
        tertiary: CiclaColors.success,
        onTertiary: CiclaColors.surface,
        tertiaryContainer: CiclaColors.surface,
        onTertiaryContainer: CiclaColors.success,
        error: CiclaColors.error,
        onError: CiclaColors.surface,
        errorContainer: CiclaColors.errorSoft,
        onErrorContainer: CiclaColors.onErrorSoft,
        onSurface: CiclaColors.text,
        onSurfaceVariant: CiclaColors.muted,
        surfaceContainerLowest: CiclaColors.surface,
        surfaceContainerLow: CiclaColors.background,
        surfaceContainer: CiclaColors.surfaceSoft,
        surfaceContainerHigh: CiclaColors.softRose,
        surfaceContainerHighest: CiclaColors.blush,
        surfaceDim: CiclaColors.surfaceSoft,
        surfaceBright: CiclaColors.surface,
        surfaceTint: Colors.transparent,
        outline: CiclaColors.border,
        outlineVariant: CiclaColors.border,
        inverseSurface: CiclaColors.text,
        onInverseSurface: CiclaColors.surface,
        inversePrimary: CiclaColors.auraPink,
      );
  final pill = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(CiclaRadius.pill),
  );
  final fieldRadius = BorderRadius.circular(CiclaRadius.md);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: ciclaFontFamily,
    scaffoldBackgroundColor: CiclaColors.background,
    dividerColor: CiclaColors.border,
    iconTheme: const IconThemeData(color: CiclaColors.text),
    textTheme: _ciclaTextTheme(),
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
        disabledBackgroundColor: const Color(0xFFF2D3DE),
        disabledForegroundColor: const Color(0xFF8A5A6C),
        minimumSize: const Size(double.infinity, 56),
        elevation: 4,
        shadowColor: CiclaColors.primary.withValues(alpha: 0.45),
        textStyle: const TextStyle(
          fontFamily: ciclaFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: CiclaColors.text,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        side: const BorderSide(color: CiclaColors.border, width: 1.5),
        textStyle: const TextStyle(
          fontFamily: ciclaFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        shape: pill,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: CiclaColors.primaryStrong,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: ciclaFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        shape: pill,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CiclaColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      helperMaxLines: 3,
      errorMaxLines: 3,
      hintStyle: const TextStyle(color: CiclaColors.muted),
      prefixIconColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.error)
            ? CiclaColors.error
            : states.contains(WidgetState.focused)
            ? CiclaColors.primary
            : CiclaColors.muted,
      ),
      suffixIconColor: CiclaColors.muted,
      errorStyle: const TextStyle(
        color: CiclaColors.error,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      border: OutlineInputBorder(borderRadius: fieldRadius),
      enabledBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: const BorderSide(color: CiclaColors.border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: const BorderSide(color: CiclaColors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: const BorderSide(color: CiclaColors.error, width: 2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: const BorderSide(color: CiclaColors.error, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: CiclaColors.text,
      contentTextStyle: const TextStyle(
        fontFamily: ciclaFontFamily,
        color: CiclaColors.surface,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CiclaRadius.md),
      ),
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

/// Display style for titles and the wordmark; screens set the size.
const editorialStyle = TextStyle(
  fontFamily: ciclaFontFamily,
  color: CiclaColors.text,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.5,
);
