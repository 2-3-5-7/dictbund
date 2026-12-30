import "dart:async";

import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/popup_shell.dart";
import "package:dictbund/ui/shell.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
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
      home: _RefreshOnResume(
        child: popupMode ? const PopupLookupShell() : const Shell(),
      ),
    );
  }
}

/// On Android the popup and the main app each keep their own state. Coming
/// back to one, it picks up what the other has saved.
class _RefreshOnResume extends ConsumerStatefulWidget {
  final Widget child;
  const _RefreshOnResume({required this.child});

  @override
  ConsumerState<_RefreshOnResume> createState() => _RefreshOnResumeState();
}

class _RefreshOnResumeState extends ConsumerState<_RefreshOnResume> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onResume: () {
        unawaited(ref.read(libraryProvider.notifier).refresh());
        unawaited(ref.read(settingsProvider.notifier).refresh());
        unawaited(ref.read(historyProvider.notifier).refresh());
        unawaited(ref.read(apiCacheProvider.notifier).refresh());
        ref.invalidate(localFilesProvider);
        ref.invalidate(missingFontsProvider);
      },
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
