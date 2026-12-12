import 'package:material_ui/material_ui.dart';

class LawhColors {
  static const paper = Color(0xFFFCF8EE);
  static const paperDeep = Color(0xFFF3EADA);
  static const ink = Color(0xFF241D16);
  static const terracotta = Color(0xFFB4653C);
  static const olive = Color(0xFF6E7B52);
  static const sand = Color(0xFFE8DCC7);
  static const night = Color(0xFF14120F);
  static const nightRaised = Color(0xFF1E1B17);
}

ThemeData buildLawhTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: LawhColors.terracotta,
    brightness: brightness,
  ).copyWith(
    primary: dark ? const Color(0xFFE0A87F) : LawhColors.terracotta,
    onPrimary: dark ? const Color(0xFF2A1708) : Colors.white,
    secondary: dark ? const Color(0xFFB9C79B) : LawhColors.olive,
    onSecondary: dark ? const Color(0xFF1B1F10) : Colors.white,
    surface: dark ? LawhColors.night : LawhColors.paper,
    onSurface: dark ? const Color(0xFFEDE6D8) : LawhColors.ink,
    surfaceContainerHighest: dark ? const Color(0xFF2A251F) : LawhColors.sand,
    surfaceContainerHigh: dark ? const Color(0xFF231F1A) : const Color(0xFFF0E7D7),
    surfaceContainerLow: dark ? const Color(0xFF1B1815) : const Color(0xFFFAF4E8),
    outlineVariant: dark ? const Color(0xFF3B342B) : const Color(0xFFDCCFB8),
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Amiri',
    scaffoldBackgroundColor: scheme.surface,
  );

  final text = base.textTheme
      .apply(
        fontFamily: 'Amiri',
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      )
      .copyWith(
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontFamily: 'Amiri',
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontFamily: 'Amiri',
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontFamily: 'Amiri',
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          fontFamily: 'Amiri',
          height: 1.5,
        ),
      );

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      margin: EdgeInsets.zero,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surfaceContainerLow,
      labelStyle: text.labelLarge,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle:
          text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll<TextStyle?>(text.labelLarge),
        shape: WidgetStatePropertyAll<OutlinedBorder?>(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
