import "package:dictbund/data/settings.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/shell.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class DictBundApp extends ConsumerWidget {
  const DictBundApp({super.key});

  static const _chinese = Locale.fromSubtags(
    languageCode: "zh",
    scriptCode: "Hans",
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(settingsProvider.select((s) => s.appearance));
    return MaterialApp(
      title: "DictBund",
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Palette.light),
      darkTheme: buildTheme(Palette.dark),
      themeMode: switch (appearance) {
        Appearance.system => ThemeMode.system,
        Appearance.light => ThemeMode.light,
        Appearance.dark => ThemeMode.dark,
      },
      // Simplified Chinese first and named as such, so Chinese text gets
      // the Simplified Chinese face and one weight throughout.
      supportedLocales: const [_chinese, Locale("en")],
      localeResolutionCallback: (locale, supported) =>
          locale?.languageCode == "en" ? const Locale("en") : _chinese,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Shell(),
    );
  }
}
