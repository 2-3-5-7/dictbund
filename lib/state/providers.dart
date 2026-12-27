// App state: the library and the settings, each loaded before the app
// starts and saved whole after every change.

import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/api_cache_store.dart";
import "package:dictbund/data/builtin.dart" as builtin;
import "package:dictbund/data/history.dart";
import "package:dictbund/data/history_store.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/word_analyzer.dart";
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
final historyStoreProvider = Provider<HistoryStore>(
  (ref) => MemoryHistoryStore(),
);
final initialHistoryProvider = Provider<LookupHistory>(
  (ref) => LookupHistory.empty,
);
final apiCacheStoreProvider = Provider<ApiCacheStore>(
  (ref) => MemoryApiCacheStore(),
);
final initialApiCacheProvider = Provider<ApiCache>((ref) => ApiCache.empty);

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

class HistoryNotifier extends Notifier<LookupHistory> {
  Future<void> _saving = Future.value();

  @override
  LookupHistory build() => ref.read(initialHistoryProvider);

  Future<void> change(LookupHistory Function(LookupHistory history) update) {
    final next = update(state);
    if (identical(next, state)) return _saving;
    state = next;
    final store = ref.read(historyStoreProvider);
    return _saving = _saving.then((_) => store.save(next));
  }

  Future<void> record({
    required String original,
    required String canonical,
    required String language,
    required PresetTextKind kind,
  }) => change(
    (h) => h.record(
      original: original,
      canonical: canonical,
      language: language,
      kind: kind,
    ),
  );
}

final historyProvider = NotifierProvider<HistoryNotifier, LookupHistory>(
  HistoryNotifier.new,
);

class ApiCacheNotifier extends Notifier<ApiCache> {
  Future<void> _saving = Future.value();

  @override
  ApiCache build() => ref.read(initialApiCacheProvider);

  Future<void> change(ApiCache Function(ApiCache cache) update) {
    final next = update(state);
    if (identical(next, state)) return _saving;
    state = next;
    final store = ref.read(apiCacheStoreProvider);
    return _saving = _saving.then((_) => store.save(next));
  }

  Future<void> put({
    required String query,
    required String dictionaryName,
    required String service,
    required String model,
    required String prompt,
    String? response,
    List<AiMessage>? messages,
  }) {
    final protected = ref.read(historyProvider).frequentWords();
    return change(
      (c) => c.put(
        query: query,
        dictionaryName: dictionaryName,
        service: service,
        model: model,
        prompt: prompt,
        response: response,
        messages: messages,
        protectedQueries: protected,
      ),
    );
  }

  Future<void> touch(String key) => change((c) => c.touch(key));
}

final apiCacheProvider = NotifierProvider<ApiCacheNotifier, ApiCache>(
  ApiCacheNotifier.new,
);

final wordAnalyzerProvider = Provider<WordAnalyzer>(
  (ref) => throw StateError("Language profiles have not been loaded"),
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
