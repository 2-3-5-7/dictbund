import "package:dictbund/app.dart";
import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/state/providers.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart" show rootBundle;
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:path_provider/path_provider.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  });
  final directory = await getApplicationSupportDirectory();
  final libraryStore = FileLibraryStore.inDirectory(directory);
  final settingsStore = FileSettingsStore.inDirectory(directory);
  final library = await libraryStore.load();
  final settings = await settingsStore.load();
  runApp(
    ProviderScope(
      overrides: [
        wordAnalyzerProvider.overrideWithValue(analyzer),
        libraryStoreProvider.overrideWithValue(libraryStore),
        initialLibraryProvider.overrideWithValue(library),
        settingsStoreProvider.overrideWithValue(settingsStore),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: const DictBundApp(),
    ),
  );
}
