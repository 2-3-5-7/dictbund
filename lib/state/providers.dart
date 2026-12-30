// App state: the library and the settings, each loaded before the app
// starts and saved whole after every change.

import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/api_cache_store.dart";
import "package:dictbund/data/app_log.dart";
import "package:dictbund/data/history.dart";
import "package:dictbund/data/history_store.dart";
import "package:dictbund/data/json_store.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/platform/windows_fonts.dart";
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

/// A document that is kept in memory and saved whole after every change.
abstract class StoredNotifier<T extends Object> extends Notifier<T> {
  late DocumentStore<T> _store;
  late T _value;

  /// Changes not known to be on disk yet, oldest first.
  final _pending = <T Function(T value)>[];
  Future<void> _queue = Future.value();

  DocumentStore<T> openStore();
  T initial();

  @override
  T build() {
    _store = openStore();
    return _value = initial();
  }

  /// Applies [update] and saves the result. Saves run one after another, so
  /// the file always ends up holding the newest value. When the file was
  /// changed elsewhere meanwhile, [update] runs again on what it holds now,
  /// so it must not depend on being called only once.
  ///
  /// The returned future fails if the save does; the change then stays and is
  /// saved along with the next one.
  Future<void> change(T Function(T value) update) {
    final next = update(_value);
    if (identical(next, _value)) return _queue;
    _pending.add(update);
    _show(next);
    return _enqueue(() async {
      // An earlier save already carried this change.
      if (_pending.isEmpty) return;
      await _takeOutsideChanges();
      final count = _pending.length;
      await _store.save(_value);
      _pending.removeRange(0, count);
    });
  }

  /// Picks up what the popup or the main app saved while this one was away.
  Future<void> refresh() => _enqueue(_takeOutsideChanges);

  Future<void> _takeOutsideChanges() async {
    final disk = await _store.reload();
    if (disk == null) return;
    _show(_pending.fold<T>(disk, (value, update) => update(value)));
  }

  void _show(T value) {
    _value = value;
    if (ref.mounted) state = value;
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final done = _queue.then((_) => task());
    // One failure must not hold up the saves after it.
    _queue = done.then(
      (_) {},
      onError: (Object err, StackTrace stack) =>
          AppLog.instance.error("store", "$runtimeType failed", err, stack),
    );
    return done;
  }
}

class LibraryNotifier extends StoredNotifier<Library> {
  @override
  LibraryStore openStore() => ref.read(libraryStoreProvider);

  @override
  Library initial() => ref.read(initialLibraryProvider);
}

final libraryProvider = NotifierProvider<LibraryNotifier, Library>(
  LibraryNotifier.new,
);

class SettingsNotifier extends StoredNotifier<AppSettings> {
  @override
  SettingsStore openStore() => ref.read(settingsStoreProvider);

  @override
  AppSettings initial() => ref.read(initialSettingsProvider);
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// The files of the local dictionaries that are on this device, by
/// [DictionaryEntry.mdx]. Invalidate it when the files may have changed.
final localFilesProvider = Provider<Map<String, MdxFiles>>((ref) {
  final paths = ref.watch(
    libraryProvider.select(
      (l) => [for (final d in l.dictionaries) ?d.mdx].join("\n"),
    ),
  );
  final folders = ref.watch(
    settingsProvider.select((st) => st.localDictionaryFolders),
  );
  if (paths.isEmpty) return const {};
  return MdxImporter.locate(paths.split("\n"), folders);
});

/// Whether [d] is a local dictionary without a file on this device.
bool isMissingHere(DictionaryEntry d, Map<String, MdxFiles> localFiles) =>
    d.kind == DictionaryKind.local && !localFiles.containsKey(d.mdx);

class HistoryNotifier extends StoredNotifier<LookupHistory> {
  @override
  HistoryStore openStore() => ref.read(historyStoreProvider);

  @override
  LookupHistory initial() => ref.read(initialHistoryProvider);

  Future<void> record({
    required String original,
    required String canonical,
    required String language,
    required PresetTextKind kind,
  }) {
    final now = DateTime.now();
    return change(
      (h) => h.record(
        original: original,
        canonical: canonical,
        language: language,
        kind: kind,
        at: now,
      ),
    );
  }
}

final historyProvider = NotifierProvider<HistoryNotifier, LookupHistory>(
  HistoryNotifier.new,
);

class ApiCacheNotifier extends StoredNotifier<ApiCache> {
  @override
  ApiCacheStore openStore() => ref.read(apiCacheStoreProvider);

  @override
  ApiCache initial() => ref.read(initialApiCacheProvider);

  Future<void> put({
    required String query,
    required String dictionaryName,
    required String service,
    required String model,
    required String prompt,
    String options = "",
    String? response,
    List<AiMessage>? messages,
  }) {
    final protected = ref.read(historyProvider).frequentWords();
    final now = DateTime.now();
    return change(
      (c) => c.put(
        query: query,
        dictionaryName: dictionaryName,
        service: service,
        model: model,
        prompt: prompt,
        options: options,
        response: response,
        messages: messages,
        protectedQueries: protected,
        at: now,
      ),
    );
  }

  Future<void> touch(String key) {
    final now = DateTime.now();
    return change((c) => c.touch(key, at: now));
  }
}

final apiCacheProvider = NotifierProvider<ApiCacheNotifier, ApiCache>(
  ApiCacheNotifier.new,
);
final wordAnalyzerProvider = Provider<WordAnalyzer>(
  (ref) => throw StateError("Language profiles have not been loaded"),
);

/// Fonts the app asks for that this computer lacks, by name.
final missingFontsProvider = FutureProvider<List<String>>(
  (ref) => findMissingFonts(),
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
