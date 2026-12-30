import "dart:async";
import "dart:io";

import "package:dictbund/app.dart";
import "package:dictbund/app_version.dart";
import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/app_update.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:dictbund/ui/api_result.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/lookup_page.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/state/update_state.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

final detector = LanguageDetector.fromBytes(
  File("assets/languages.json.gz").readAsBytesSync(),
);

final analyzer = WordAnalyzer(detector, {
  for (final lang in ["de", "en"])
    lang: LemmaLexicon(
      ByteData.sublistView(File("assets/lemmas/$lang.bin").readAsBytesSync()),
    ),
});

Library sampleLibrary() => const Library(
  dictionaries: [
    DictionaryEntry(
      id: "dwds",
      name: "DWDS (DE-DE)",
      web: WebDictionaryConfig(urlTemplate: "https://www.dwds.de/wb/<word>"),
    ),
    DictionaryEntry(
      id: "en_de",
      name: "Collins (EN-DE)",
      web: WebDictionaryConfig(urlTemplate: "https://example.com/en-de/<word>"),
    ),
    DictionaryEntry(
      id: "chatgpt",
      name: "ChatGPT Definition (zh-CN)",
      web: WebDictionaryConfig(
        urlTemplate: "https://chatgpt.com/",
        chat: WebDictionaryChat(inputSelector: "textarea", prompt: "translate"),
      ),
    ),
  ],
  prompts: [
    PromptTemplate(id: "translate", name: "翻译", text: "Translate <word>"),
  ],
  presets: [
    Preset(
      id: "p_de_word",
      name: "德语查词",
      dictionaryIds: ["dwds"],
      rule: PresetRule(kind: PresetTextKind.word, language: "de"),
    ),
    Preset(
      id: "p_de_sent",
      name: "德语查句",
      dictionaryIds: ["chatgpt"],
      rule: PresetRule(kind: PresetTextKind.sentence, language: "de"),
    ),
    Preset(
      id: "p_en_de",
      name: "英德查词",
      dictionaryIds: ["en_de"],
      rule: PresetRule(kind: PresetTextKind.word, language: "en"),
    ),
  ],
);

/// Enough for the heading that leads to the AI services.
const oneApiDictionary = Library(
  dictionaries: [
    DictionaryEntry(
      id: "api",
      name: "First",
      web: WebDictionaryConfig(urlTemplate: "", api: WebDictionaryApi()),
    ),
  ],
);

Widget app(
  MemoryLibraryStore store, {
  List<String> missingFonts = const [],
  FakeUpdates? updates,
}) {
  return ProviderScope(
    overrides: [
      missingFontsProvider.overrideWith((ref) async => missingFonts),
      wordAnalyzerProvider.overrideWithValue(analyzer),
      libraryStoreProvider.overrideWithValue(store),
      initialLibraryProvider.overrideWithValue(store.library),
      settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      updateClientProvider.overrideWithValue(updates ?? FakeUpdates()),
    ],
    child: const DictBundApp(),
  );
}

class FakeUpdates implements UpdateClient {
  final AppUpdate? update;
  final finish = Completer<void>();
  int checks = 0;

  /// Null stands for no connection.
  FakeUpdates([this.update = const AppUpdate(version: appVersion)]);

  @override
  bool get downloads => true;

  @override
  Future<AppUpdate> latest() async {
    checks++;
    return update ?? (throw const SocketException("offline"));
  }

  @override
  Future<void> install(AppUpdate update, void Function(double) onProgress) {
    onProgress(0.42);
    return finish.future;
  }
}

/// A Chinese system at [width] by [height].
void screen(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
}

class _CountingProfiles implements AiProfiles {
  int requests = 0;
  @override
  Future<AiProfile?> read(String id) async {
    requests++;
    return null;
  }

  @override
  Future<void> save(String id, AiProfile? profile) =>
      throw UnimplementedError();
}

class _MemoryProfiles implements AiProfiles {
  final Map<String, AiProfile> _saved = {};

  @override
  Future<AiProfile?> read(String id) async => _saved[id];

  @override
  Future<void> save(String id, AiProfile? profile) async {
    if (profile == null) {
      _saved.remove(id);
    } else {
      _saved[id] = profile;
    }
  }
}

void main() {
  testWidgets("only the active API tab asks once and retries on demand", (
    tester,
  ) async {
    final profiles = _CountingProfiles();
    Future<void> show(String word, {bool active = true}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiProfilesProvider.overrideWithValue(profiles)],
          child: MaterialApp(
            home: Scaffold(
              body: ApiResult(
                config: const WebDictionaryApi(
                  provider: "openrouter",
                  model: "openai/gpt-4o-mini",
                ),
                word: word,
                prompt: word,
                active: active,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show("Haus", active: false);
    expect(profiles.requests, 0);
    await show("Haus");
    await show("Haus", active: false);
    await show("Haus");
    expect(profiles.requests, 1);
    await show("Garten", active: false);
    expect(profiles.requests, 1);
    await show("Garten");
    expect(profiles.requests, 2);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(profiles.requests, 3);
  });

  testWidgets("settings stay light without a global language selector", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    await tester.tap(find.byKey(const ValueKey("nav_3")));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byKey(const ValueKey("openAbout"))))
          .brightness,
      Brightness.light,
    );
    expect(find.text("学习语言"), findsNothing);
  });

  testWidgets("missing fonts are told at start and listed in settings", (
    tester,
  ) async {
    screen(tester, 1280, 2000);
    await tester.pumpWidget(
      app(MemoryLibraryStore(), missingFonts: const ["Roboto"]),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("缺少字体"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("nav_3")));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("missingFonts")), findsOneWidget);
  });

  testWidgets("picker is filtered and manual choices expire on resubmit", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    final library = sampleLibrary().copyWith(
      dictionaries: [const DictionaryEntry(id: "demo", name: "Demo")],
    );
    final store = MemoryLibraryStore(library);
    await tester.pumpWidget(app(store));
    Future<void> lookup(String query) async {
      await tester.enterText(find.byKey(const ValueKey("searchField")), query);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }

    await lookup("Gift");
    expect(find.text("德语查词"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("presetPicker")));
    await tester.pumpAndSettle();
    expect(find.text("德语查句"), findsNothing);
    expect(find.text("全部词典"), findsNothing);
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, "英德查词"));
    await tester.pumpAndSettle();
    expect(find.text("英德查词"), findsOneWidget);
    await lookup("Gift");
    expect(find.text("德语查词"), findsOneWidget);
    expect(store.library, same(library));
    await lookup("bonjour");
    expect(find.text("没有匹配的预设"), findsOneWidget);
    expect(find.byKey(const ValueKey("presetPicker")), findsNothing);
  });

  testWidgets("the popup bar has room for the base form button", (
    tester,
  ) async {
    screen(tester, 360, 800);
    final library = sampleLibrary();
    final store = MemoryLibraryStore(
      library.copyWith(
        presets: [
          const Preset(
            id: "p_long",
            name: "德语查词专用的很长很长的名字",
            dictionaryIds: ["dwds"],
            rule: PresetRule(kind: PresetTextKind.word, language: "de"),
          ),
          ...library.presets,
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wordAnalyzerProvider.overrideWithValue(analyzer),
          libraryStoreProvider.overrideWithValue(store),
          initialLibraryProvider.overrideWithValue(store.library),
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        ],
        child: const DictBundApp(popupMode: true),
      ),
    );
    Future<void> lookup(String text) async {
      DesktopHotkeys.instance.dispatch(LookupTextEvent(text));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    String effective() => tester
        .widget<WebDictionaryPage>(find.byType(WebDictionaryPage).first)
        .word;
    final toggle = find.byKey(const ValueKey("lemmaSwitch"));
    final bar = find.byKey(const ValueKey("popupDragHandle"));
    await lookup("Suchen");
    expect(effective(), "Suche");
    expect(tester.getSize(bar).height, 36);
    expect(
      tester.getRect(find.byKey(const ValueKey("presetPicker"))).right,
      lessThan(tester.getCenter(bar).dx - 19),
    );
    expect(
      tester.getRect(toggle).left,
      greaterThan(tester.getCenter(bar).dx + 19),
    );
    final expand = find.byKey(const ValueKey("popupExpandBtn"));
    expect(
      tester.getRect(expand).left - tester.getRect(toggle).right,
      greaterThanOrEqualTo(24),
    );
    String shown() =>
        tester.widget<MiddleEllipsisText>(find.byType(MiddleEllipsisText)).text;
    expect(shown(), "Suche");
    expect(find.byTooltip("查原形 · Suchen → Suche"), findsOneWidget);
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 300));
    expect(effective(), "Suchen");
    expect(shown(), "Suchen");
    await lookup("Geschwindigkeiten");
    expect(shown(), "Geschwindigkeiten");
    expect(
      tester.getRect(expand).left - tester.getRect(toggle).right,
      greaterThanOrEqualTo(24),
    );
    expect(tester.takeException(), isNull);
    await lookup("Haus");
    expect(toggle, findsNothing);
  });

  test("a long word keeps its beginning and its end", () {
    String shorten(String word, int most) =>
        MiddleEllipsisText.shorten(word, (text) => text.length <= most);
    expect(shorten("Suchen", 12), "Suchen");
    expect(shorten("Geschwindigkeiten", 12), "Ges…igkeiten");
    expect(shorten("Krankenhäuser", 12), "Kra…enhäuser");
    expect(shorten("Krankenhaus", 2), "…us");
  });

  testWidgets("phone presets can be copied, disabled and edited", (
    tester,
  ) async {
    screen(tester, 360, 800);
    final store = MemoryLibraryStore(sampleLibrary());
    await tester.pumpWidget(app(store));
    await tester.tap(find.byKey(const ValueKey("nav_2")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("德语查词"));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("editorCopy")));
    await tester.pumpAndSettle();
    expect(store.library.presets[1].name, "德语查词 副本");
    expect(find.widgetWithText(TextField, "德语查词 副本"), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppSwitch).first);
    await tester.pumpAndSettle();
    expect(store.library.presets.first.enabled, isFalse);
    await tester.tap(find.text("德语查句"));
    await tester.pumpAndSettle();
    expect(find.text("自动切换"), findsNothing);
    await tester.tap(find.text("移动端").last);
    await tester.pumpAndSettle();
    expect(store.library.presets[2].rule.device, PresetDevice.mobile);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final start = tester.getCenter(find.text("德语查句"));
    final destination = tester.getCenter(find.text("德语查词"));
    final drag = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 1; i <= 8; i++) {
      await drag.moveTo(Offset.lerp(start, destination, i / 8)!);
      await tester.pump(const Duration(milliseconds: 60));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(store.library.presets.first.name, "德语查句");
  });

  group("preset dictionaries", () {
    Library many() => Library(
      dictionaries: [
        for (var i = 0; i < 60; i++)
          DictionaryEntry(
            id: "d$i",
            name: "Dict $i",
            label: i.isEven ? "德中-词" : "德中-句",
            enabled: i != 41,
            web: const WebDictionaryConfig(urlTemplate: "https://a.b/<word>"),
          ),
      ],
      presets: const [
        Preset(id: "p", name: "德语", dictionaryIds: ["d5", "d3"]),
      ],
    );

    Future<MemoryLibraryStore> open(WidgetTester tester) async {
      screen(tester, 1000, 1200);
      final store = MemoryLibraryStore(many());
      await tester.pumpWidget(app(store));
      await tester.tap(find.byKey(const ValueKey("nav_2")));
      await tester.pumpAndSettle();
      await tester.tap(find.text("德语"));
      await tester.pumpAndSettle();
      return store;
    }

    Future<void> tick(WidgetTester tester, String name) async {
      await tester.tap(find.text(name), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }

    double top(WidgetTester tester, String name) =>
        tester.getTopLeft(find.text(name)).dy;

    List<String> chosen(MemoryLibraryStore store) =>
        store.library.presets.single.dictionaryIds;

    testWidgets("search only hides rows, Escape clears it", (tester) async {
      final store = await open(tester);
      final search = find.byKey(const ValueKey("presetSearch"));
      await tester.enterText(search, "dict 1 德中-词");
      await tester.pumpAndSettle();
      expect(find.text("Dict 11"), findsNothing);
      expect(find.byIcon(Icons.drag_handle), findsNothing);
      await tick(tester, "Dict 12");
      await tick(tester, "Dict 14");
      await tick(tester, "Dict 10");
      expect(top(tester, "Dict 14"), greaterThan(top(tester, "Dict 12")));
      expect(top(tester, "Dict 10"), greaterThan(top(tester, "Dict 14")));
      expect(top(tester, "Dict 16"), greaterThan(top(tester, "Dict 10")));
      await tick(tester, "Dict 14");
      expect(top(tester, "Dict 14"), greaterThan(top(tester, "Dict 10")));
      expect(top(tester, "Dict 14"), lessThan(top(tester, "Dict 16")));
      expect(chosen(store), ["d12", "d10", "d5", "d3"]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.byIcon(Icons.drag_handle), findsNWidgets(4));
      expect(top(tester, "Dict 10"), greaterThan(top(tester, "Dict 12")));
      expect(top(tester, "Dict 0"), greaterThan(top(tester, "Dict 10")));

      await tester.enterText(search, "nothing");
      await tester.pumpAndSettle();
      expect(find.text("没有匹配的词典"), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.drag_handle), findsNWidgets(4));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets("only the selected ones have an order of their own", (
      tester,
    ) async {
      final store = await open(tester);
      expect(top(tester, "Dict 3"), greaterThan(top(tester, "Dict 5")));
      final step = top(tester, "Dict 3") - top(tester, "Dict 5");
      final drag = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle).first),
      );
      for (var i = 0; i < 8; i++) {
        await drag.moveBy(Offset(0, step / 6));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(chosen(store), ["d3", "d5"]);
      await tick(tester, "Dict 0");
      await tick(tester, "Dict 1");
      expect(chosen(store), ["d0", "d1", "d3", "d5"]);
      await tick(tester, "Dict 0");
      await tick(tester, "Dict 0");
      expect(chosen(store), ["d1", "d0", "d3", "d5"]);
      await tick(tester, "Dict 0");
      await tick(tester, "Dict 1");
      await tick(tester, "Dict 3");
      expect(chosen(store), ["d5"]);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text("德语"));
      await tester.pumpAndSettle();
      expect(top(tester, "Dict 3"), greaterThan(top(tester, "Dict 2")));
      expect(top(tester, "Dict 4"), greaterThan(top(tester, "Dict 3")));
    });

    testWidgets("ticking far down keeps the place", (tester) async {
      final store = await open(tester);
      final page = find.byType(CustomScrollView).last;
      await tester.drag(page, const Offset(0, -2200));
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: page, matching: find.byType(Scrollable)).first,
      );
      final offset = scroll.position.pixels;
      expect(find.text("Dict 5"), findsNothing);
      for (final i in [40, 41, 42]) {
        final next = top(tester, "Dict ${i + 1}");
        await tick(tester, "Dict $i");
        expect(find.text("Dict $i"), findsNothing);
        expect(top(tester, "Dict ${i + 1}"), next);
        expect(scroll.position.pixels, offset);
      }
      expect(chosen(store), ["d40", "d41", "d42", "d5", "d3"]);
    });
  });

  testWidgets("a local dictionary without its file here is skipped", (
    tester,
  ) async {
    screen(tester, 1000, 800);
    final dir = Directory.systemTemp.createTempSync("dictbund-local-ui-");
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory("${dir.path}/a").createSync();
    File("${dir.path}/a/x.mdx").writeAsStringSync("");
    final store = MemoryLibraryStore(
      const Library(
        dictionaries: [
          DictionaryEntry(id: "here", name: "Oxford", mdx: "a/x.mdx"),
          DictionaryEntry(id: "gone", name: "Oxford", mdx: "b/x.mdx"),
        ],
        presets: [
          Preset(id: "p", name: "Words", dictionaryIds: ["here", "gone"]),
        ],
      ),
    );
    final settings = AppSettings(localDictionaryFolders: [dir.path]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wordAnalyzerProvider.overrideWithValue(analyzer),
          libraryStoreProvider.overrideWithValue(store),
          initialLibraryProvider.overrideWithValue(store.library),
          settingsStoreProvider.overrideWithValue(
            MemorySettingsStore(settings),
          ),
          initialSettingsProvider.overrideWithValue(settings),
        ],
        child: const DictBundApp(),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DictBundApp)),
    );
    final files = container.read(localFilesProvider);
    expect(files.keys, ["a/x.mdx"]);
    await tester.tap(find.byKey(const ValueKey("nav_2")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Words"));
    await tester.pumpAndSettle();
    expect(find.text("a/x.mdx"), findsOneWidget);
    expect(find.text("本机没有"), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("nav_1")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("a/x.mdx"));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("editorDelete")), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text("本机没有 · b/x.mdx"));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("editorDelete")));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, "删除"));
    await tester.pumpAndSettle();
    expect(store.library.dictionaries.single.id, "here");
    expect(store.library.presets.single.dictionaryIds, ["here"]);
  });

  test("the About page shows the version in pubspec.yaml", () {
    final pubspec = File("pubspec.yaml").readAsStringSync();
    expect(pubspec, contains("\nversion: $appVersion+"));
    // The app shows this file's newest entry when it offers an update.
    final changelog = File("CHANGELOG.md").readAsStringSync();
    final newest = RegExp(r"^## (.+)$", multiLine: true).firstMatch(changelog);
    expect(newest![1], appVersion);
  });

  testWidgets("opening the settings finds a new version to install", (
    tester,
  ) async {
    screen(tester, 400, 1200);
    final updates = FakeUpdates(
      const AppUpdate(
        version: "99.0.0",
        changes: [
          (version: "99.0.0", notes: "· 新功能"),
          (version: "0.1.0", notes: "· 旧功能"),
        ],
        androidSize: 30 * 1024 * 1024,
      ),
    );
    await tester.pumpWidget(app(MemoryLibraryStore(), updates: updates));
    expect(updates.checks, 0);
    await tester.tap(find.byKey(const ValueKey("nav_3")).last);
    await tester.pumpAndSettle();
    expect(find.text("版本 $appVersion · 有新版本 99.0.0"), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey("openAbout")));
    await tester.pumpAndSettle();
    expect(find.text("版本 $appVersion · MIT License"), findsOneWidget);
    expect(find.text("· 新功能"), findsOneWidget);
    expect(find.text("· 旧功能"), findsNothing);
    expect(find.text("更新到 99.0.0（30.0 MB）"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("updateButton")));
    await tester.pump();
    expect(find.text("正在下载 42%"), findsOneWidget);
    updates.finish.complete();
    await tester.pumpAndSettle();
    expect(find.text("更新到 99.0.0（30.0 MB）"), findsOneWidget);
    expect(updates.checks, 1);
  });

  testWidgets("a failed check is only told when asked for", (tester) async {
    screen(tester, 400, 1200);
    final updates = FakeUpdates(null);
    await tester.pumpWidget(app(MemoryLibraryStore(), updates: updates));
    await tester.tap(find.byKey(const ValueKey("nav_3")).last);
    await tester.pumpAndSettle();
    expect(find.text("版本 $appVersion"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("openAbout")));
    await tester.pumpAndSettle();
    expect(find.textContaining("连接失败"), findsNothing);
    await tester.tap(find.byKey(const ValueKey("updateButton")));
    await tester.pumpAndSettle();
    expect(find.textContaining("连接失败"), findsOneWidget);
    expect(updates.checks, 2);
  });

  testWidgets("a long path keeps its file name", (tester) async {
    Future<void> show(double width) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: width,
            child: const PathText("Oxford/Advanced/oed.mdx", prefix: "Off · "),
          ),
        ),
      ),
    );
    await show(700);
    expect(find.text("Off · Oxford/Advanced/oed.mdx"), findsOneWidget);
    expect(find.byType(Tooltip), findsNothing);
    await show(260);
    final text = tester.widget<Text>(find.byType(Text)).data!;
    expect(text, startsWith("Off · …"));
    expect(text, endsWith("/oed.mdx"));
    expect(
      tester.widget<Tooltip>(find.byType(Tooltip)).message,
      "Oxford/Advanced/oed.mdx",
    );
  });

  testWidgets("phone: bottom bar with four icon pages", (tester) async {
    screen(tester, 400, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(BookLogo), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byKey(ValueKey("nav_$i")),
        ),
        findsOneWidget,
      );
    }
  });

  for (final width in [320.0, 360.0, 800.0, 1280.0]) {
    testWidgets("lookup toggle keeps original and restores base at $width", (
      tester,
    ) async {
      screen(tester, width, 800);
      final store = MemoryLibraryStore(sampleLibrary());
      await tester.pumpWidget(app(store));
      final field = find.byKey(const ValueKey("searchField"));
      final toggle = find.byKey(const ValueKey("lemmaSwitch"));
      Future<void> lookup(String input) async {
        await tester.enterText(field, input);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      String effective() => tester
          .widget<WebDictionaryPage>(find.byType(WebDictionaryPage).first)
          .word;
      expect(find.descendant(of: field, matching: toggle), findsOneWidget);
      expect(find.text("原形"), findsOneWidget);
      expect(
        find.descendant(of: toggle, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await lookup("Häusern");
      expect(effective(), "Haus");
      expect(find.byType(BookLogo), findsNothing);
      expect(find.byTooltip("查原形 · Häusern → Haus"), findsOneWidget);
      final single = find.byKey(const ValueKey("presetNameOnly"));
      expect(single, findsOneWidget);
      expect(find.byKey(const ValueKey("presetPicker")), findsNothing);
      expect(tester.getSize(single).width, lessThanOrEqualTo(76));
      final fieldWidth = tester.getSize(field).width;
      final buttonWidth = tester.getSize(toggle).width;
      expect(tester.getRect(field).contains(tester.getCenter(toggle)), isTrue);
      expect(
        tester.getCenter(single).dy,
        closeTo(tester.getCenter(field).dy, 1),
      );
      expect(tester.widget<TextField>(field).controller!.text, "Häusern");
      await tester.tap(toggle);
      await tester.pump(const Duration(milliseconds: 300));
      expect(effective(), "Häusern");
      expect(find.text("原形"), findsOneWidget);
      expect(
        find.descendant(of: toggle, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      expect(tester.getSize(toggle).width, buttonWidth);
      expect(find.text("德语查词"), findsOneWidget);
      await tester.tap(toggle);
      await tester.pump(const Duration(milliseconds: 300));
      expect(effective(), "Haus");
      await lookup("children");
      expect(effective(), "child");
      await lookup("Guten Morgen");
      expect(effective(), "Guten Morgen");
      await lookup("Gift");
      expect(effective(), "Gift");
      expect(single, findsNothing);
      expect(
        tester.getSize(field).width,
        inInclusiveRange(fieldWidth - 30, fieldWidth),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey("presetPicker"))).width,
        lessThanOrEqualTo(100),
      );
      await tester.tap(find.byKey(const ValueKey("presetPicker")));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<String>, "英德查词"),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(effective(), "gift");
      await tester.tap(find.byKey(const ValueKey("clearSearch")));
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text("原形"), findsOneWidget);
      expect(
        find.descendant(of: toggle, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
    });
  }

  testWidgets("Esc clears the search box only on the lookup page", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    await tester.pumpWidget(app(MemoryLibraryStore(sampleLibrary())));
    final field = find.byKey(const ValueKey("searchField"));
    TextField box() => tester.widget<TextField>(field);
    await tester.enterText(field, "Haus");
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey("nav_3")));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tap(find.byKey(const ValueKey("nav_0")));
    await tester.pump();
    expect(box().controller!.text, "Haus");

    box().focusNode!.unfocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(box().controller!.text, isEmpty);
    expect(box().focusNode!.hasFocus, isTrue);
    // As with the clear button, the result stays.
    final page = find.byType(WebDictionaryPage).first;
    expect(tester.widget<WebDictionaryPage>(page).word, "Haus");

    // The same key pressed inside an embedded page.
    await tester.enterText(field, "Haus");
    tester.widget<WebDictionaryPage>(page).onEscape!();
    await tester.pump();
    await tester.pump();
    expect(box().controller!.text, isEmpty);
    expect(box().focusNode!.hasFocus, isTrue);
  });

  testWidgets("desktop: rail on the left aligned with search bar", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    final rail = find.byKey(const ValueKey("desktopRail"));
    expect(rail, findsOneWidget);
    expect(
      find.descendant(of: rail, matching: find.byType(BookLogo)),
      findsNothing,
    );
    expect(find.byType(BookLogo), findsOneWidget);
    expect(find.text("DictBund"), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    final navRect = tester.getRect(find.byKey(const ValueKey("nav_0")));
    final searchRect = tester.getRect(
      find.byKey(const ValueKey("searchField")),
    );
    expect(navRect.top, searchRect.top);
    expect(navRect.height, searchRect.height);
  });

  testWidgets("empty lookup page opens sync import in one tap", (tester) async {
    screen(tester, 1280, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    expect(find.text("还没有词典"), findsWidgets);
    await tester.tap(find.byKey(const ValueKey("lookupOpenSync")));
    await tester.pumpAndSettle();
    expect(find.byType(SyncPage), findsOneWidget);
  });

  testWidgets("sentence lookup switches preset and resizes dictionary list", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    final store = MemoryLibraryStore(sampleLibrary());
    await tester.pumpWidget(app(store));
    expect(find.byKey(const ValueKey("presetPicker")), findsNothing);

    // A sentence switches to the sentence preset and shows its tabs.
    await tester.enterText(
      find.byKey(const ValueKey("searchField")),
      "Ich habe heute keine Zeit.",
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    // Native WebView2 cannot finish loading in a Windows widget test.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("德语查句"), findsOneWidget);
    expect(find.byKey(const ValueKey("dictionaryList")), findsOneWidget);
    expect(
      find.widgetWithText(ListTile, "ChatGPT Definition (zh-CN)"),
      findsOne,
    );
    final list = find.byKey(const ValueKey("dictionaryList"));
    final handle = find.byKey(const ValueKey("dictionaryDivider"));
    final initial = tester.getSize(list).width;
    expect(initial, inInclusiveRange(128.0, 260.0));
    await tester.drag(handle, const Offset(-400, 0));
    await tester.pump();
    expect(tester.getSize(list).width, 128);
    await tester.drag(handle, const Offset(500, 0));
    await tester.pump();
    expect(tester.getSize(list).width, 260);
    await tester.tap(handle);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(handle);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(list).width, initial);
  });

  testWidgets("add sheet lists every kind with a description", (tester) async {
    screen(tester, 1280, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    await tester.tap(find.byKey(const ValueKey("nav_1")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("添加词典").last);
    await tester.pumpAndSettle();
    for (final key in [
      "sheetAddWeb",
      "sheetAddChat",
      "sheetAddApi",
      "sheetAddLocal",
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    expect(find.byKey(const ValueKey("sheetAddBuiltIns")), findsNothing);
    expect(find.byKey(const ValueKey("sheetImport")), findsNothing);
    expect(find.textContaining("Dictionariez"), findsNothing);
  });

  testWidgets("add and edit an API dictionary with model and test button", (
    tester,
  ) async {
    screen(tester, 360, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.byKey(const ValueKey("nav_1")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("添加词典").last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("sheetAddApi")));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("formUrl")), findsNothing);
    expect(find.byKey(const ValueKey("apiFetchModelsBtn")), findsOneWidget);
    expect(find.byKey(const ValueKey("apiDictTestBtn")), findsOneWidget);
    expect(find.text("打开词条时自动发送"), findsNothing);
    await tester.enterText(find.byKey(const ValueKey("formName")), "My API");
    await tester.enterText(
      find.byKey(const ValueKey("apiDictModelField")),
      "openai/gpt-4o-mini",
    );
    expect(find.text("请选择提示词模板"), findsOneWidget);
    // A template made from here is chosen at once.
    final addPrompt = find.byKey(const ValueKey("promptAdd"));
    await tester.ensureVisible(addPrompt);
    await tester.tap(addPrompt);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("promptName")), "德语单词");
    await tester.enterText(
      find.byKey(const ValueKey("promptText")),
      "Explain <word>",
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text("请选择提示词模板"), findsNothing);
    expect(find.text("德语单词"), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final api = store.library.dictionaries.single.web!.api!;
    expect(api.provider, AiService.openrouter.name);
    expect(api.model, "openai/gpt-4o-mini");
    expect(api.prompt, store.library.prompts.single.id);
    expect(
      store.library.questionOf(store.library.dictionaries.single, "Haus"),
      "Explain Haus",
    );

    // The heading of the AI dictionaries leads to the same templates.
    await tester.tap(find.byKey(const ValueKey("promptTemplates_api")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("德语单词"));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("editorDelete")));
    await tester.pumpAndSettle();
    expect(find.textContaining("My API"), findsWidgets);
    expect(find.byKey(const ValueKey("promptDeleteConfirm")), findsNothing);
    await tester.tap(find.text("知道了"));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey("promptText")),
      "Define <word>",
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(store.library.prompts.single.text, "Define <word>");
    // Opening a new one and leaving again adds nothing.
    await tester.tap(find.byKey(const ValueKey("promptListAdd")));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(store.library.prompts, hasLength(1));
    // One that no dictionary uses can go.
    await tester.tap(find.byKey(const ValueKey("promptListAdd")));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("promptText")), "Spare");
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text("未命名"));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("editorDelete")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("promptDeleteConfirm")));
    await tester.pumpAndSettle();
    expect(store.library.prompts.single.name, "德语单词");
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text("My API"));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey("editorCopy")));
    await tester.pumpAndSettle();
    expect(find.text("已复制，现在编辑的是副本"), findsOneWidget);
    expect(find.widgetWithText(TextField, "副本"), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey("formLabel")), "德中-句");
    await tester.enterText(
      find.byKey(const ValueKey("apiDictModelField")),
      "gpt-6-luna",
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    List<String> shown() => [
      for (final d in store.library.dictionaries)
        "${d.name} [${d.label}] ${d.web!.api!.model}",
    ];
    const first = "My API [] openai/gpt-4o-mini";
    const second = "My API [德中-句] gpt-6-luna";
    expect(shown(), [first, second]);
    expect(find.text("德中-句"), findsOneWidget);

    // Hold the first one, then drag it below the second.
    final names = find.text("My API");
    final drag = await tester.startGesture(tester.getCenter(names.first));
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(shown(), [second, first]);

    // Two columns on a wide window: onto the place it should take.
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    final target = tester.getCenter(names.at(0));
    final held = await tester.startGesture(tester.getCenter(names.at(1)));
    await tester.pump(const Duration(milliseconds: 600));
    final other = find.text("德中-句");
    final before = tester.getTopLeft(other);
    await held.moveTo(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // The other one has already made room.
    final after = tester.getTopLeft(other);
    expect(after.dx, greaterThan(before.dx + 300));
    await held.up();
    await tester.pump();
    expect(tester.getTopLeft(other), after);
    await tester.pumpAndSettle();
    expect(shown(), [first, second]);

    // A mouse needs no long press, and a click still opens the editor.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.physicalSize = const Size(1290, 800);
    await tester.pumpAndSettle();
    await tester.dragFrom(
      tester.getCenter(names.at(1)),
      tester.getCenter(names.at(0)) - tester.getCenter(names.at(1)),
    );
    await tester.pumpAndSettle();
    expect(shown(), [second, first]);
    await tester.tap(names.at(1));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byKey(const ValueKey("formName")));
    final delete = tester.getRect(find.text("删除"));
    expect(delete.right, moreOrLessEquals(field.right, epsilon: 1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    "dictionaries page shows local refresh and folder manage icons on section header",
    (tester) async {
      screen(tester, 1000, 800);
      final dir = Directory.systemTemp.createTempSync("dictbund-folder-ui-");
      addTearDown(() => dir.deleteSync(recursive: true));
      final settingsStore = MemorySettingsStore(
        AppSettings(localDictionaryFolders: [dir.path]),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wordAnalyzerProvider.overrideWithValue(analyzer),
            libraryStoreProvider.overrideWithValue(MemoryLibraryStore()),
            initialLibraryProvider.overrideWithValue(Library.empty),
            settingsStoreProvider.overrideWithValue(settingsStore),
            initialSettingsProvider.overrideWithValue(settingsStore.settings),
          ],
          child: const DictBundApp(),
        ),
      );
      await tester.tap(find.byKey(const ValueKey("nav_1")));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey("localRefreshBtn")), findsOneWidget);
      expect(
        find.byKey(const ValueKey("localFoldersManageBtn")),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey("localFoldersManageBtn")));
      await tester.pumpAndSettle();
      expect(find.text(dir.path), findsOneWidget);
    },
  );

  testWidgets("a new web dictionary is checked and auto-saved", (tester) async {
    screen(tester, 1280, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.byKey(const ValueKey("nav_1")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("添加词典").last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("sheetAddWeb")));
    await tester.pumpAndSettle();
    expect(find.text("页面样式（CSS）"), findsWidgets);
    expect(find.text("空格换成"), findsNothing);
    final css = find.byKey(const ValueKey("formCss"));
    final blockAds = find.widgetWithText(SwitchListTile, "去广告");
    expect(
      tester.getTopLeft(css).dy - tester.getBottomLeft(blockAds).dy,
      greaterThanOrEqualTo(20),
    );
    await tester.enterText(find.byKey(const ValueKey("formName")), "DWDS");
    await tester.enterText(
      find.byKey(const ValueKey("formUrl")),
      "https://www.dwds.de/wb/",
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text("网址里要有 <word>"), findsOneWidget);
    expect(store.library.dictionaries, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey("formUrl")),
      "https://www.dwds.de/wb/<word>",
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(store.library.dictionaries.single.name, "DWDS");
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text("dwds.de"), findsOneWidget);
  });

  testWidgets("API settings auto-save and show inline connection test status", (
    tester,
  ) async {
    screen(tester, 800, 800);
    final profiles = _MemoryProfiles();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStoreProvider.overrideWithValue(MemoryLibraryStore()),
          initialLibraryProvider.overrideWithValue(oneApiDictionary),
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          aiProfilesProvider.overrideWithValue(profiles),
        ],
        child: const DictBundApp(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey("nav_1")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("apiServicesBtn")));
    await tester.pumpAndSettle();
    expect(find.text("本机未配置"), findsNWidgets(3));
    await tester.tap(find.text("OpenRouter"));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("apiTestBtn")), findsOneWidget);
    expect(find.byKey(const ValueKey("apiModelField")), findsNothing);
    expect(find.text("设为默认服务"), findsNothing);
    // Incomplete config shows gentle inline error when testing.
    await tester.tap(find.byKey(const ValueKey("apiTestBtn")));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("apiTestResult")), findsOneWidget);
    // Enter valid key -> clears old result and auto-saves under OpenRouter.
    await tester.enterText(
      find.byKey(const ValueKey("apiKeyField")),
      "sk-test-123",
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("apiTestResult")), findsNothing);
    final saved = await profiles.read("openrouter");
    expect(saved?.endpoint, AiService.openrouter.endpoint);
    expect(saved?.key, "sk-test-123");
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text("openrouter.ai"), findsOneWidget);
  });

  testWidgets("several services of one kind keep their own address and key", (
    tester,
  ) async {
    screen(tester, 800, 900);
    final profiles = _MemoryProfiles();
    final store = MemoryLibraryStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStoreProvider.overrideWithValue(store),
          initialLibraryProvider.overrideWithValue(oneApiDictionary),
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          aiProfilesProvider.overrideWithValue(profiles),
        ],
        child: const DictBundApp(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey("nav_1")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("apiServicesBtn")));
    await tester.pumpAndSettle();

    Future<void> enter(String key, String text) =>
        tester.enterText(find.byKey(ValueKey(key)), text);
    Future<void> back() async {
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }

    final add = find.byKey(const ValueKey("apiServiceAdd"));
    // Opening the page and leaving again adds nothing.
    await tester.tap(add);
    await tester.pumpAndSettle();
    await back();
    expect(store.library.services, AiConnection.defaults);

    await tester.tap(add);
    await tester.pumpAndSettle();
    await enter("apiNameField", "Relay");
    await enter("apiUrlField", "https://relay.example.com/v1/chat/completions");
    await enter("apiKeyField", "relay-key");
    await tester.pump(const Duration(milliseconds: 400));
    await back();
    // Left right after typing, and without a name.
    await tester.tap(add);
    await tester.pumpAndSettle();
    await enter("apiUrlField", "https://studio.example.com/chat/completions");
    await enter("apiKeyField", "studio-key");
    await back();

    final [relay, studio] = store.library.services.skip(3).toList();
    expect(relay.name, "Relay");
    expect(studio.name, "OpenAI 兼容接口 2");
    expect((await profiles.read(relay.id))?.key, "relay-key");
    expect((await profiles.read(studio.id))?.key, "studio-key");
    expect(store.library.encode(), isNot(contains("relay-key")));
    expect(store.library.encode(), isNot(contains("relay.example.com")));
    expect(find.text("OpenAI 兼容接口 · relay.example.com"), findsOneWidget);
    expect(find.text("OpenAI 兼容接口 · studio.example.com"), findsOneWidget);

    final luna = DictionaryEntry(
      id: "x",
      name: "Luna",
      web: WebDictionaryConfig(
        urlTemplate: "",
        api: WebDictionaryApi(provider: relay.id, model: "m"),
      ),
    );
    final scope = tester.element(find.byType(DictBundApp));
    final container = ProviderScope.containerOf(scope, listen: false);
    final library = container.read(libraryProvider.notifier);
    await library.change((l) => l.addDictionary(luna));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Relay"));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("apiDelete")));
    await tester.pumpAndSettle();
    expect(find.textContaining("Luna"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("apiDeleteConfirm")));
    await tester.pumpAndSettle();
    expect(store.library.service(relay.id), isNull);
    expect(await profiles.read(relay.id), isNull);
    expect((await profiles.read(studio.id))?.key, "studio-key");
  });
}
