// App state: the library and the settings, each loaded before the app
// starts and saved whole after every change.

import "dart:async";

import "package:dictbund/data/builtin.dart" as builtin;
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

/// Overridden in main with the file stores and what they held at start.
final libraryStoreProvider = Provider<LibraryStore>(
  (ref) => MemoryLibraryStore(),
);
final initialLibraryProvider = Provider<Library>((ref) => Library.empty);
final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => MemorySettingsStore(),
);
final initialSettingsProvider = Provider<AppSettings>(
  (ref) => const AppSettings(),
);

class LibraryNotifier extends Notifier<Library> {
  Future<void> _saving = Future.value();

  @override
  Library build() => ref.read(initialLibraryProvider);

  /// Applies [update] and saves the result. Saves run one after another,
  /// so the file always ends up holding the newest library.
  Future<void> change(Library Function(Library library) update) {
    final next = update(state);
    state = next;
    final store = ref.read(libraryStoreProvider);
    return _saving = _saving.then((_) => store.save(next));
  }

  /// Adds the built-in dictionaries and presets that are not there yet.
  Future<builtin.BuiltInResult> addBuiltIns() async {
    final result = builtin.addBuiltIns(state);
    await change((_) => result.library);
    return result;
  }
}

final libraryProvider = NotifierProvider<LibraryNotifier, Library>(
  LibraryNotifier.new,
);

class SettingsNotifier extends Notifier<AppSettings> {
  Future<void> _saving = Future.value();

  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  Future<void> change(AppSettings Function(AppSettings settings) update) {
    final next = update(state);
    state = next;
    final store = ref.read(settingsStoreProvider);
    return _saving = _saving.then((_) => store.save(next));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// The word or sentence on the lookup page, set when a lookup starts.
class QueryNotifier extends Notifier<String> {
  @override
  String build() => "";

  void set(String query) => state = query.trim();
}

final queryProvider = NotifierProvider<QueryNotifier, String>(
  QueryNotifier.new,
);

/// Which of the four pages is showing.
class PageIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void set(int index) => state = index;
}

final pageIndexProvider = NotifierProvider<PageIndexNotifier, int>(
  PageIndexNotifier.new,
);

/// The preset a lookup of [text] switches to by itself, if any: the first
/// preset set to switch automatically whose rule fits the text. Only when
/// no preset is chosen or the chosen one also switches by itself, so a
/// preset picked by hand stays.
String? autoPresetFor(Library library, String text, String studyLanguage) {
  final current = library.currentPreset;
  if (current != null && !current.rule.auto) return null;
  for (final preset in library.presets) {
    if (preset.rule.fits(text, studyLanguage)) return preset.id;
  }
  return null;
}
