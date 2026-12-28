import "dart:io";

import "package:dictbund/data/history.dart";
import "package:dictbund/data/history_store.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/settings_page.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";

class _FailingOnce extends MemoryHistoryStore {
  bool failed = false;

  @override
  Future<void> save(LookupHistory value) async {
    if (!failed) {
      failed = true;
      throw const FileSystemException("disk full");
    }
    await super.save(value);
  }
}

Future<void> _record(ProviderContainer container, String word) => container
    .read(historyProvider.notifier)
    .record(
      original: word,
      canonical: word,
      language: "de",
      kind: PresetTextKind.word,
    );

Set<String> _words(LookupHistory history) => {
  for (final e in history.entries) e.word,
};

/// One running copy of the app: the main app or the popup.
Future<ProviderContainer> _app(Directory dir) async {
  final store = FileHistoryStore.inDirectory(dir);
  final loaded = await store.load();
  final container = ProviderContainer(
    overrides: [
      historyStoreProvider.overrideWithValue(store),
      initialHistoryProvider.overrideWithValue(loaded),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test("a failed save is reported and made up for by the next one", () async {
    final store = _FailingOnce();
    final container = ProviderContainer(
      overrides: [historyStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    await expectLater(
      _record(container, "Haus"),
      throwsA(isA<FileSystemException>()),
    );
    await _record(container, "Baum");
    expect(_words(store.history), {"Haus", "Baum"});
  });

  test("the popup and the main app keep each other's history", () async {
    final dir = await Directory.systemTemp.createTemp("dictbund-state-");
    addTearDown(() => dir.deleteSync(recursive: true));
    final main = await _app(dir);
    await _record(main, "Haus");
    final popup = await _app(dir);
    await _record(popup, "Baum");

    // Saving without having seen the popup's entry keeps it.
    await Future.wait([_record(main, "Weg"), _record(main, "Tag")]);
    expect(_words(main.read(historyProvider)), {"Haus", "Baum", "Weg", "Tag"});

    // Coming back to the front shows what the other one saved.
    await popup.read(historyProvider.notifier).refresh();
    expect(_words(popup.read(historyProvider)), {"Haus", "Baum", "Weg", "Tag"});

    // Clearing clears everything, and the other one does not bring it back.
    await popup.read(historyProvider.notifier).change((h) => h.clear());
    await _record(main, "Neu");
    final saved = await FileHistoryStore.inDirectory(dir).load();
    expect(_words(saved), {"Neu"});
  });

  test("valid JSON of the wrong shape is set aside", () async {
    final dir = await Directory.systemTemp.createTemp("dictbund-state-");
    addTearDown(() => dir.deleteSync(recursive: true));
    File("${dir.path}/history.json").writeAsStringSync('{"entries":"none"}');
    expect((await FileHistoryStore.inDirectory(dir).load()).isEmpty, isTrue);
    expect(File("${dir.path}/history.json.broken").existsSync(), isTrue);
  });

  test("the version on the About page is the one in pubspec.yaml", () {
    final pubspec = File("pubspec.yaml").readAsStringSync();
    expect(pubspec, contains("version: $appVersion+"));
  });
}
