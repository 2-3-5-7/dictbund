// The look of DictBund: cream paper, deep brown ink, a terracotta accent
// and a little muted gold, with soft corners and quiet borders instead of
// shadows.
//
// Decoration is kept to a few quiet places (see decor.dart) and never
// reaches lookup results or dictionary pages.

import "dart:io";

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

const wideLayoutWidth = 720.0;

class Palette {
  final Brightness brightness;
  final Color paper;
  final Color apiCanvas;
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
    required this.apiCanvas,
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
    apiCanvas: Color(0xFFFAFBF8),
    surface: Color(0xFFFFFCF7),
    raised: Color(0xFFF3ECE1),
    ink: Color(0xFF2B1D15),
    inkSoft: Color(0xFF5E4C3F),
    accent: Color(0xFFBF5B3A),
    onAccent: Color(0xFFFFFAF4),
    accentSoft: Color(0xFFF4DED3),
    gold: Color(0xFFB39058),
    line: Color(0xFFE6DCCC),
  );

  static Palette of(BuildContext context) => light;
}

/// Headings: prefer installed Noto Sans CJK SC on Windows, falling back to
/// Microsoft YaHei UI and system serifs so no font files ship with the app.
List<String> get headingFonts => [
  if (!kIsWeb && Platform.isWindows) "Noto Sans CJK SC",
  if (!kIsWeb && Platform.isWindows) "Microsoft YaHei UI",
  "Georgia",
  "Noto Serif",
  "Noto Serif CJK SC",
  "Source Han Serif SC",
  "Songti SC",
  "SimSun",
  "serif",
];

/// Body text. On Windows, prefer system-installed Noto Sans CJK SC and fall
/// back cleanly to Microsoft YaHei UI so Chinese text stays consistent even on
/// PCs without Noto installed.
List<String> get bodyFonts => [
  "Noto Sans CJK SC",
  "Source Han Sans SC",
  if (!kIsWeb && Platform.isWindows) "Microsoft YaHei UI",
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
  final desktop =
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.paper,
    visualDensity: VisualDensity.adaptivePlatformDensity,
    splashFactory: desktop ? NoSplash.splashFactory : null,
    splashColor: desktop ? Colors.transparent : null,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.windows: _QuietFadeTransitionsBuilder(),
        TargetPlatform.linux: _QuietFadeTransitionsBuilder(),
        TargetPlatform.macOS: _QuietFadeTransitionsBuilder(),
      },
    ),
    fontFamily: !kIsWeb && Platform.isWindows ? "Noto Sans CJK SC" : null,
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
  final cardRadius = BorderRadius.circular(12);
  final controlRadius = BorderRadius.circular(9);
  final quietBorder = OutlineInputBorder(
    borderRadius: controlRadius,
    borderSide: BorderSide(color: p.line),
  );
  final buttonMinSize = desktop ? const Size(52, 36) : const Size(64, 44);
  final buttonPadding = desktop
      ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
      : const EdgeInsets.symmetric(horizontal: 18, vertical: 11);
  // Keep UI font sizes on even integers (12 / 14 / 16 / ...) so 150% Windows
  // DPI maps to exact physical pixels without half-pixel horizontal blur.
  final buttonText = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    fontFamily: !kIsWeb && Platform.isWindows ? "Noto Sans CJK SC" : null,
    fontFamilyFallback: bodyFonts,
  );
  final navLabelText = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    fontFamily: !kIsWeb && Platform.isWindows ? "Noto Sans CJK SC" : null,
    fontFamilyFallback: bodyFonts,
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
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(8),
      crossAxisMargin: 3,
      mainAxisMargin: 6,
      trackColor: const WidgetStatePropertyAll(Colors.transparent),
      trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
      thickness: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? 7.0
            : 5.0,
      ),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.dragged)) {
          return p.inkSoft.withValues(alpha: 0.52);
        }
        if (states.contains(WidgetState.hovered)) {
          return p.inkSoft.withValues(alpha: 0.38);
        }
        return p.inkSoft.withValues(alpha: 0.20);
      }),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: cardRadius,
        side: BorderSide(color: p.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: quietBorder,
      enabledBorder: quietBorder,
      focusedBorder: quietBorder.copyWith(
        borderSide: const BorderSide(color: Color(0xFF8F8277), width: 1.2),
      ),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) {
        if (states.contains(WidgetState.error)) {
          return TextStyle(color: scheme.error);
        }
        return TextStyle(
          color: states.contains(WidgetState.focused) ? p.ink : p.inkSoft,
        );
      }),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.ink,
      selectionColor: p.gold.withValues(alpha: 0.26),
      selectionHandleColor: p.inkSoft,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: controlRadius),
        minimumSize: buttonMinSize,
        padding: buttonPadding,
        textStyle: buttonText,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        backgroundColor: p.surface,
        side: BorderSide(color: p.line),
        shape: RoundedRectangleBorder(borderRadius: controlRadius),
        minimumSize: buttonMinSize,
        padding: buttonPadding,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.ink,
        shape: RoundedRectangleBorder(borderRadius: controlRadius),
        minimumSize: desktop ? const Size(44, 34) : const Size(48, 40),
        padding: desktop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        textStyle: buttonText,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: controlRadius),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: p.line)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? p.raised : p.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.ink : p.inkSoft,
        ),
        textStyle: WidgetStatePropertyAll(buttonText.copyWith(fontSize: 12)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: p.surface,
      selectedColor: p.raised,
      side: BorderSide(color: p.line),
      shape: RoundedRectangleBorder(borderRadius: controlRadius),
      labelStyle: buttonText.copyWith(color: p.ink, fontSize: 12),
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
      indicatorShape: RoundedRectangleBorder(borderRadius: controlRadius),
      selectedIconTheme: IconThemeData(color: p.ink, size: 22),
      unselectedIconTheme: IconThemeData(color: p.inkSoft, size: 21),
      selectedLabelTextStyle: navLabelText.copyWith(color: p.ink),
      unselectedLabelTextStyle: navLabelText.copyWith(color: p.inkSoft),
      labelType: NavigationRailLabelType.all,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.ink,
      unselectedLabelColor: p.inkSoft,
      indicatorColor: p.inkSoft,
      dividerColor: p.line,
      tabAlignment: TabAlignment.start,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.line),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.inkSoft,
      shape: RoundedRectangleBorder(borderRadius: cardRadius),
    ),
    switchTheme: SwitchThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashRadius: 0,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? Colors.transparent : p.line,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Color(0xFF9B897A)
            : p.paper,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? p.surface
            : p.inkSoft.withValues(alpha: 0.48),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 550),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.ink,
        borderRadius: BorderRadius.circular(6),
      ),
      textStyle: navLabelText.copyWith(color: p.paper, fontSize: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(color: p.paper),
      shape: RoundedRectangleBorder(borderRadius: controlRadius),
    ),
  );
}

class _QuietFadeTransitionsBuilder extends PageTransitionsBuilder {
  const _QuietFadeTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    return FadeTransition(opacity: fade, child: child);
  }
}
