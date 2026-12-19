import "package:dictbund/app.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/state/providers.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

Widget app(MemoryLibraryStore store) => ProviderScope(
  overrides: [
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

void main() {
  testWidgets("phone: bottom bar with four labelled pages", (tester) async {
    screen(tester, 400, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    expect(find.byType(NavigationBar), findsOneWidget);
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

  testWidgets("desktop: rail on the left", (tester) async {
    screen(tester, 1280, 800);
    await tester.pumpWidget(app(MemoryLibraryStore()));
    expect(find.byType(NavigationRail), findsOneWidget);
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
    expect(store.library.currentPreset?.name, "德语查词");

    // A sentence switches to the sentence preset and shows its tabs.
    await tester.enterText(
      find.byKey(const ValueKey("searchField")),
      "Ich habe heute keine Zeit.",
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(store.library.currentPreset?.name, "德语查句");
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.widgetWithText(Tab, "ChatGPT Definition (zh-CN)"), findsOne);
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
      "sheetImport",
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    expect(find.textContaining("后面的版本会加"), findsNWidgets(2));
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
