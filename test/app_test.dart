import "dart:io";
import "dart:typed_data";

import "package:dictbund/app.dart";
import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/ui/api_result.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/web/web_page.dart";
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
        chat: WebDictionaryChat(
          inputSelector: "textarea",
          prompt: "Explain <word>",
          translationPrompt: "Translate <word>",
        ),
      ),
    ),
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

Widget app(MemoryLibraryStore store) => ProviderScope(
  overrides: [
    wordAnalyzerProvider.overrideWithValue(analyzer),
    libraryStoreProvider.overrideWithValue(store),
    initialLibraryProvider.overrideWithValue(store.library),
    settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
  ],
  child: const DictBundApp(),
);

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
  Future<AiProfile?> read(AiService service) async {
    requests++;
    return null;
  }

  @override
  Future<void> save(AiService service, AiProfile? profile) =>
      throw UnimplementedError();
}

class _MemoryProfiles implements AiProfiles {
  final Map<AiService, AiProfile> _saved = {};

  @override
  Future<AiProfile?> read(AiService service) async => _saved[service];

  @override
  Future<void> save(AiService service, AiProfile? profile) async {
    if (profile == null) {
      _saved.remove(service);
    } else {
      _saved[service] = profile;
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

  testWidgets("phone presets can be copied, disabled and edited", (
    tester,
  ) async {
    screen(tester, 360, 800);
    final store = MemoryLibraryStore(sampleLibrary());
    await tester.pumpWidget(app(store));
    await tester.tap(find.byKey(const ValueKey("nav_2")));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("复制预设").first);
    await tester.pumpAndSettle();
    expect(store.library.presets.last.name, "德语查词 副本");
    await tester.tap(find.byType(AppSwitch).first);
    await tester.pumpAndSettle();
    expect(store.library.presets.first.enabled, isFalse);
    await tester.tap(find.text("德语查句"));
    await tester.pumpAndSettle();
    expect(find.text("自动切换"), findsNothing);
    await tester.tap(find.text("移动端").last);
    await tester.pumpAndSettle();
    expect(store.library.presets[1].rule.device, PresetDevice.mobile);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final handles = find.byIcon(Icons.drag_handle);
    final start = tester.getCenter(handles.first);
    final destination = tester.getCenter(handles.at(2));
    final drag = await tester.startGesture(start);
    await tester.pump();
    for (var i = 1; i <= 8; i++) {
      await drag.moveTo(Offset.lerp(start, destination, i / 8)!);
      await tester.pump(const Duration(milliseconds: 60));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(store.library.presets.first.name, "德语查句");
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
      expect(find.text("还原"), findsOneWidget);
      await lookup("Häusern");
      expect(effective(), "Haus");
      expect(find.byType(BookLogo), findsNothing);
      expect(find.byTooltip("词形还原 · Häusern → Haus"), findsOneWidget);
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
      expect(find.text("原词"), findsOneWidget);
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
      expect(find.text("还原"), findsOneWidget);
    });
  }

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
    await tester.enterText(
      find.byKey(const ValueKey("apiPrompt")),
      "Explain <word>",
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final api = store.library.dictionaries.single.web!.api!;
    expect(api.manual, isFalse);
    expect(api.provider, AiService.openrouter.name);
    expect(api.model, "openai/gpt-4o-mini");
    expect(api.promptFor("Haus"), "Explain Haus");
    await tester.tap(find.text("My API"));
    await tester.pumpAndSettle();
    expect(find.text("Explain <word>"), findsOneWidget);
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
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          aiProfilesProvider.overrideWithValue(profiles),
        ],
        child: const DictBundApp(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey("nav_3")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("AI 服务设置"));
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
    final saved = await profiles.read(AiService.openrouter);
    expect(saved?.endpoint, AiService.openrouter.endpoint);
    expect(saved?.key, "sk-test-123");
  });
}
