import "package:dictbund/ui/popup_shell.dart";
import "package:dictbund/ui/shell.dart";
import "package:dictbund/ui/theme.dart";
import "package:material_ui/material_ui.dart";

class DictBundApp extends StatelessWidget {
  final bool popupMode;
  const DictBundApp({super.key, this.popupMode = false});

  static const _chinese = Locale.fromSubtags(
    languageCode: "zh",
    scriptCode: "Hans",
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "DictBund",
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Palette.light),
      themeMode: ThemeMode.light,
      // Simplified Chinese first and named as such, so Chinese text gets
      // the Simplified Chinese face and one weight throughout.
      supportedLocales: const [_chinese, Locale("en")],
      localeResolutionCallback: (locale, supported) =>
          locale?.languageCode == "en" ? const Locale("en") : _chinese,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: popupMode ? const PopupLookupShell() : const Shell(),
    );
  }
}
