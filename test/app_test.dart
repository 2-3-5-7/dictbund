import "dart:io";
import "dart:typed_data";

import "package:dictbund/app.dart";
import "package:dictbund/data/builtin.dart";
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
  Future<AiService> defaultService() async => AiService.openai;
  @override
  Future<AiProfile?> read(AiService service) async {
    requests++;
    return null;
  }

  @override
  Future<void> save(
    AiService service,
    AiProfile? profile, {
    bool makeDefault = false,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets("only the active API tab asks once, and manual waits for send", (
    tester,
  ) async {
    final profiles = _CountingProfiles();
    Future<void> show(
      String word, {
      bool manual = false,
      bool active = true,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiProfilesProvider.overrideWithValue(profiles)],
          child: MaterialApp(
            home: Scaffold(
              body: ApiResult(
                config: WebDictionaryApi(manual: manual),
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
    await show("Garten", manual: true);
    expect(profiles.requests, 1);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(profiles.requests, 2);
  });

  test("Built-in Collins CSS is scoped to dictionary pages", () {
    final entries = builtInDictionaries().where(
      (e) => e.name.startsWith("Collins"),
    );
    expect(entries.length, 2);
    for (final e in entries) {
      expect(
        e.config.css,
        startsWith("@scope (html:has(body > main > #main_content article))"),
      );
      expect(e.config.css, endsWith("\n}"));
    }
  });
  testWidgets("settings stay light without a global language selector", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    await tester.tap(find.text("设置").first);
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
    final library = addBuiltIns(Library.empty).library.copyWith(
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
    final store = MemoryLibraryStore(addBuiltIns(Library.empty).library);
    await tester.pumpWidget(app(store));
    await tester.tap(find.text("预设").first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("复制预设").first);
    await tester.pumpAndSettle();
    expect(store.library.presets.last.name, "德语查词 副本");
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(store.library.presets.first.enabled, isFalse);
    await tester.tap(find.text("德语查句"));
    await tester.pumpAndSettle();
    expect(find.text("自动切换"), findsNothing);
    await tester.tap(find.text("移动端").last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("presetSave")));
    await tester.pumpAndSettle();
    expect(store.library.presets[1].rule.device, PresetDevice.mobile);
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

  testWidgets("phone: bottom bar with four labelled pages", (tester) async {
    screen(tester, 400, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(BookLogo), findsOneWidget);
    for (final label in ["查词", "词典", "预设", "设置"]) {
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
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
      final store = MemoryLibraryStore(addBuiltIns(Library.empty).library);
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
      expect(
        find.byType(BookLogo),
        width >= 720 ? findsOneWidget : findsNothing,
      );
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

  testWidgets("desktop: rail on the left", (tester) async {
    screen(tester, 1280, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byType(BookLogo),
      ),
      findsOneWidget,
    );
    expect(find.text("DictBund"), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets("empty lookup page adds the built-ins in one tap", (
    tester,
  ) async {
    screen(tester, 1280, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    expect(find.text("还没有词典"), findsWidgets);
    await tester.tap(find.byKey(const ValueKey("lookupAddBuiltIns")));
    await tester.pumpAndSettle();
    expect(store.library.dictionaries, isNotEmpty);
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
    await tester.tap(find.text("词典").first);
    await tester.pumpAndSettle();
    await tester.tap(find.text("添加词典").last);
    await tester.pumpAndSettle();
    for (final key in [
      "sheetAddBuiltIns",
      "sheetAddWeb",
      "sheetAddChat",
      "sheetAddApi",
      "sheetAddLocal",
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    expect(find.byKey(const ValueKey("sheetImport")), findsNothing);
    expect(find.textContaining("Dictionariez"), findsNothing);
  });

  testWidgets("add and edit a manual API dictionary without a URL field", (
    tester,
  ) async {
    screen(tester, 360, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text("词典").first);
    await tester.pumpAndSettle();
    await tester.tap(find.text("添加词典").last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("sheetAddApi")));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("formUrl")), findsNothing);
    await tester.enterText(find.byKey(const ValueKey("formName")), "My API");
    await tester.enterText(
      find.byKey(const ValueKey("apiPrompt")),
      "Explain <word>",
    );
    await tester.tap(find.byKey(const ValueKey("formSave")));
    await tester.pumpAndSettle();
    final api = store.library.dictionaries.single.web!.api!;
    expect(api.manual, isTrue);
    expect(api.promptFor("Haus"), "Explain Haus");
    await tester.tap(find.text("My API"));
    await tester.pumpAndSettle();
    expect(find.text("Explain <word>"), findsOneWidget);
  });

  testWidgets("local form requires an MDX selection", (tester) async {
    screen(tester, 360, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text("词典").first);
    await tester.pumpAndSettle();
    await tester.tap(find.text("添加词典").last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("sheetAddLocal")));
    await tester.pumpAndSettle();
    expect(find.text("选择 MDX 词典"), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey("formName")), "Local");
    await tester.tap(find.byKey(const ValueKey("formSave")));
    await tester.pumpAndSettle();
    expect(store.library.dictionaries, isEmpty);
    expect(find.textContaining("请选择一本 MDX"), findsOneWidget);
  });

  testWidgets("a new web dictionary is checked and saved", (tester) async {
    screen(tester, 1280, 800);
    final store = MemoryLibraryStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text("词典").first);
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
    await tester.tap(find.byKey(const ValueKey("formSave")));
    await tester.pumpAndSettle();
    expect(find.text("网址里要有 <word>"), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey("formUrl")),
      "https://www.dwds.de/wb/<word>",
    );
    await tester.tap(find.byKey(const ValueKey("formSave")));
    await tester.pumpAndSettle();
    expect(store.library.dictionaries.single.name, "DWDS");
    expect(find.text("dwds.de"), findsOneWidget);
  });
}
