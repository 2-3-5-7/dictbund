import "dart:async";
import "dart:io";

import "package:dictbund/app.dart";
import "package:dictbund/data/api_cache_store.dart";
import "package:dictbund/data/app_log.dart";
import "package:dictbund/data/history_store.dart";
import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/native_licenses.dart";
import "package:dictbund/data/sync_record.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/state/sync_state.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:path_provider/path_provider.dart";

int? _resolveRemoteDebugPort(List<String> args, AppSettings settings) {
  if (kIsWeb || !Platform.isWindows) return null;
  for (final arg in args) {
    if (arg.startsWith("--remote-debugging-port=")) {
      final port = int.tryParse(arg.split("=").last.trim());
      if (port != null && port > 0 && port <= 65535) return port;
    }
  }
  final envPort = int.tryParse(
    Platform.environment["DICTBUND_DEBUG_PORT"]?.trim() ?? "",
  );
  if (envPort != null && envPort > 0 && envPort <= 65535) return envPort;
  return settings.webRemoteDebug ? defaultWindowsRemoteDebugPort : null;
}

Future<void> main(List<String> args) async {
  final startWatch = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  // Flutter starts with a grey status bar on Android.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Color(0x00000000)),
  );
  final directory = await getApplicationSupportDirectory();
  await AppLog.instance.initialize(directory);
  final data = await rootBundle.load("assets/languages.json.gz");
  final detector = await compute(
    LanguageDetector.fromBytes,
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  final analyzer = WordAnalyzer(detector, {
    for (final code in ["de", "en"])
      code: LemmaLexicon(await rootBundle.load("assets/lemmas/$code.bin")),
  });
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      "Simplemma",
    ], await rootBundle.loadString("assets/lemmas/NOTICE.txt"));
    yield LicenseEntryWithLineBreaks(["wordfreq"], detector.notice);
    final native = await rootBundle.loadString("assets/native_licenses.txt");
    yield* Stream.fromIterable(parseNativeLicenses(native));
  });
  final libraryStore = FileLibraryStore.inDirectory(directory);
  final settingsStore = FileSettingsStore.inDirectory(directory);
  final historyStore = FileHistoryStore.inDirectory(directory);
  final apiCacheStore = FileApiCacheStore.inDirectory(directory);
  final syncRecordStore = FileSyncRecordStore.inDirectory(directory);
  final library = await libraryStore.load();
  final settings = await settingsStore.load();
  configureWindowsRemoteDebugPort(_resolveRemoteDebugPort(args, settings));
  await configureAndroidRemoteDebug(settings.webRemoteDebug);
  final androidInit = await AndroidBridge.instance.initialize();
  final startupLookup = androidInit.text.isNotEmpty
      ? androidInit.text
      : extractStartupLookupArg(args);
  DesktopHotkeys.instance.initialize(initialLookup: startupLookup);
  unawaited(DesktopHotkeys.instance.apply(settings));
  final history = await historyStore.load();
  final apiCache = await apiCacheStore.load();
  final syncRecord = await syncRecordStore.load();
  AppLog.instance.info(
    "app",
    "Ready in ${startWatch.elapsedMilliseconds}ms "
        "(dicts=${library.dictionaries.length}, presets=${library.presets.length}, "
        "history=${history.length}, apiCache=${apiCache.length})",
  );
  runApp(
    ProviderScope(
      overrides: [
        wordAnalyzerProvider.overrideWithValue(analyzer),
        libraryStoreProvider.overrideWithValue(libraryStore),
        initialLibraryProvider.overrideWithValue(library),
        settingsStoreProvider.overrideWithValue(settingsStore),
        initialSettingsProvider.overrideWithValue(settings),
        historyStoreProvider.overrideWithValue(historyStore),
        initialHistoryProvider.overrideWithValue(history),
        apiCacheStoreProvider.overrideWithValue(apiCacheStore),
        initialApiCacheProvider.overrideWithValue(apiCache),
        syncRecordStoreProvider.overrideWithValue(syncRecordStore),
        initialSyncRecordProvider.overrideWithValue(syncRecord),
      ],
      child: DictBundApp(popupMode: androidInit.popup),
    ),
  );
}
