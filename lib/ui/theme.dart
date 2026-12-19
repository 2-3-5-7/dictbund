// The look of DictBund: cream paper, deep brown ink, a terracotta accent
// and a little muted gold, with soft corners and quiet borders instead of
// shadows. Dark mode is warm charcoal, never blue-black.
//
// Decoration is kept to a few quiet places (see decor.dart) and never
// reaches lookup results or dictionary pages.

import "dart:io";

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

class Palette {
  final Brightness brightness;
  final Color paper;
  final Color surface;
  final Color raised;
  final Color ink;
  final Color inkSoft;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color gold;
  final Color line;

  const Palette({
    required this.brightness,
    required this.paper,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.inkSoft,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.gold,
    required this.line,
  });

  static const light = Palette(
    brightness: Brightness.light,
    paper: Color(0xFFFAF6EF),
    surface: Color(0xFFFFFCF7),
    raised: Color(0xFFF3ECE1),
    ink: Color(0xFF3B2A20),
    inkSoft: Color(0xFF7A6656),
    accent: Color(0xFFBF5B3A),
    onAccent: Color(0xFFFFFAF4),
    accentSoft: Color(0xFFF4DED3),
    gold: Color(0xFFB39058),
    line: Color(0xFFE6DCCC),
  );

  static const dark = Palette(
    brightness: Brightness.dark,
    paper: Color(0xFF262220),
    surface: Color(0xFF2E2926),
    raised: Color(0xFF38322E),
    ink: Color(0xFFEFE7DC),
    inkSoft: Color(0xFFB5A898),
    accent: Color(0xFFE08A68),
    onAccent: Color(0xFF2A1A12),
    accentSoft: Color(0xFF4A3329),
    gold: Color(0xFFC6A66C),
    line: Color(0xFF47403A),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Serif for headings: the system's own serif faces, so no font files
/// ship with the app.
const headingFonts = [
  "Georgia",
  "Noto Serif",
  "Noto Serif CJK SC",
  "Source Han Serif SC",
  "Songti SC",
  "SimSun",
  "serif",
];

/// Body text. On Windows, Microsoft YaHei UI comes first so Chinese text
/// keeps one weight instead of mixing in a Japanese face.
List<String> get bodyFonts => [
  if (!kIsWeb && Platform.isWindows) "Microsoft YaHei UI",
  "Noto Sans CJK SC",
  "Source Han Sans SC",
  "PingFang SC",
];

ThemeData buildTheme(Palette p) {
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.ink,
    secondary: p.gold,
    onSecondary: p.paper,
    secondaryContainer: p.raised,
    onSecondaryContainer: p.ink,
    tertiary: p.gold,
    onTertiary: p.paper,
    error: const Color(0xFFB3261E),
    onError: Colors.white,
    surface: p.paper,
    onSurface: p.ink,
    onSurfaceVariant: p.inkSoft,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.raised,
    surfaceContainerHighest: p.raised,
    outline: p.line,
    outlineVariant: p.line,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.paper,
    fontFamilyFallback: bodyFonts,
  );
  TextStyle? serif(TextStyle? style, {FontWeight weight = FontWeight.w600}) =>
      style?.copyWith(
        fontFamily: headingFonts.first,
        fontFamilyFallback: [...headingFonts.skip(1), ...bodyFonts],
        fontWeight: weight,
        color: p.ink,
      );
  final text = base.textTheme;
  final radius = BorderRadius.circular(14);
  final quietBorder = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: p.line),
  );
  return base.copyWith(
    textTheme: text.copyWith(
      displaySmall: serif(text.displaySmall),
      headlineMedium: serif(text.headlineMedium),
      headlineSmall: serif(text.headlineSmall),
      titleLarge: serif(text.titleLarge),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: serif(text.titleLarge),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: p.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: quietBorder,
      enabledBorder: quietBorder,
      focusedBorder: quietBorder.copyWith(
        borderSide: BorderSide(color: p.accent, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        side: BorderSide(color: p.line),
        shape: RoundedRectangleBorder(borderRadius: radius),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accentSoft,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accentSoft,
      labelType: NavigationRailLabelType.all,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.accent,
      unselectedLabelColor: p.inkSoft,
      indicatorColor: p.accent,
      dividerColor: p.line,
      tabAlignment: TabAlignment.start,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.inkSoft,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStatePropertyAll(p.line),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(color: p.paper),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
  );
}
