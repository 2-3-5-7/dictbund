import "package:dictbund/app.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/state/providers.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:path_provider/path_provider.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final directory = await getApplicationSupportDirectory();
  final libraryStore = FileLibraryStore.inDirectory(directory);
  final settingsStore = FileSettingsStore.inDirectory(directory);
  final library = await libraryStore.load();
  final settings = await settingsStore.load();
  runApp(
    ProviderScope(
      overrides: [
        libraryStoreProvider.overrideWithValue(libraryStore),
        initialLibraryProvider.overrideWithValue(library),
        settingsStoreProvider.overrideWithValue(settingsStore),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: const DictBundApp(),
    ),
  );
}
