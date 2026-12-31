import "dart:io";

import "package:dictbund/app.dart";
import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/settings_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

final _detector = LanguageDetector.fromBytes(
  File("assets/languages.json.gz").readAsBytesSync(),
);

final _analyzer = WordAnalyzer(_detector, {
  for (final lang in ["de", "en"])
    lang: LemmaLexicon(
      ByteData.sublistView(File("assets/lemmas/$lang.bin").readAsBytesSync()),
    ),
});

void main() {
  group("Desktop hotkey parsing & CLI extraction", () {
    test("parses valid desktop shortcuts and rejects bare letters", () {
      final altF1 = parseDesktopHotkey("Alt+F1");
      expect(altF1, isNotNull);
      expect(altF1!.modifiers, HotkeyMods.alt);
      expect(altF1.virtualKey, 0x70);
      expect(altF1.canonical, "Alt+F1");

      final ctrlAltD = parseDesktopHotkey("alt + ctrl + d");
      expect(ctrlAltD, isNotNull);
      expect(ctrlAltD!.modifiers, HotkeyMods.ctrl | HotkeyMods.alt);
      expect(ctrlAltD.virtualKey, 0x44);
      expect(ctrlAltD.canonical, "Ctrl+Alt+D");

      final bareF2 = parseDesktopHotkey("f2");
      expect(bareF2?.canonical, "F2");

      expect(parseDesktopHotkey("a"), isNull);
      expect(parseDesktopHotkey(""), isNull);
      expect(parseDesktopHotkey("Ctrl+"), isNull);
    });

    test("extractStartupLookupArg parses --lookup flags", () {
      expect(extractStartupLookupArg(["--lookup", "Haus"]), "Haus");
      expect(
        extractStartupLookupArg(["--foo", "--lookup=Guten Morgen"]),
        "Guten Morgen",
      );
      expect(extractStartupLookupArg(["--other"]), isNull);
    });

    test("AppSettings persists desktop shortcut preferences", () {
      const defaults = AppSettings();
      expect(defaults.summonHotkey, defaultSummonHotkey);
      expect(defaults.doubleCtrlCLookup, isTrue);
      expect(defaults.altDoubleClickLookup, isTrue);

      final custom = defaults
          .withSummonHotkey("Ctrl+Alt+D")
          .withDoubleCtrlCLookup(false)
          .withAltDoubleClickLookup(false);
      final restored = AppSettings.fromJson(custom.toJson());
      expect(restored.summonHotkey, "Ctrl+Alt+D");
      expect(restored.doubleCtrlCLookup, isFalse);
      expect(restored.altDoubleClickLookup, isFalse);

      final cleared = custom.withSummonHotkey("");
      expect(AppSettings.fromJson(cleared.toJson()).summonHotkey, "");
    });
  });

  testWidgets(
    "SettingsPage shows desktop shortcuts only on Windows and saves changes",
    (tester) async {
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      final store = MemorySettingsStore();

      Widget buildSettings(TargetPlatform platform) => ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(store),
          initialSettingsProvider.overrideWithValue(store.settings),
        ],
        child: MaterialApp(
          locale: const Locale("zh", "CN"),
          supportedLocales: const [Locale("zh", "CN"), Locale("en")],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildTheme(Palette.light).copyWith(platform: platform),
          home: const SettingsPage(),
        ),
      );

      // Hidden on Android.
      await tester.pumpWidget(buildSettings(TargetPlatform.android));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey("desktopShortcutsCard")), findsNothing);

      // Android has the selection button instead, on a page of its own.
      final bridge = AndroidBridge.instance;
      bridge.selectionAppsForTest = [
        (package: "org.example.zebra", name: "Zebra", on: true),
        (package: "org.example.apple", name: "Apple", on: false),
        (package: "org.example.pear", name: "Pear", on: false),
      ];
      bridge.copyLookupForTest = (allowed: false, on: false);
      addTearDown(() {
        bridge.selectionAppsForTest = null;
        bridge.copyLookupForTest = null;
      });
      await tester.tap(find.byKey(const ValueKey("selectionLookupTile")));
      await tester.pumpAndSettle();
      expect(find.textContaining("DictBund 选字查词"), findsOneWidget);

      // Copied text can only be looked up once adb has allowed it.
      final copy = find.byKey(const ValueKey("selectionLookupCopy"));
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(find.textContaining("READ_LOGS"), findsOneWidget);
      expect(bridge.copyLookupForTest!.on, isFalse);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      bridge.copyLookupForTest = (allowed: true, on: false);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(bridge.copyLookupForTest!.on, isTrue);

      // The chosen app comes first.
      Finder row(String app) => find.byKey(ValueKey("selectionApp:$app"));
      final apple = row("org.example.apple");
      final zebra = row("org.example.zebra");
      await tester.scrollUntilVisible(
        apple,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.getTopLeft(zebra).dy,
        lessThan(tester.getTopLeft(apple).dy),
      );
      await tester.tap(apple);
      await tester.pumpAndSettle();
      expect(
        bridge.selectionAppsForTest!.where((a) => a.on).map((a) => a.name),
        ["Zebra", "Apple"],
      );

      // The list can be searched.
      await tester.enterText(
        find.byKey(const ValueKey("selectionAppFilter")),
        "app",
      );
      await tester.pumpAndSettle();
      expect(apple, findsOneWidget);
      expect(zebra, findsNothing);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      // Shown on Windows.
      await tester.pumpWidget(buildSettings(TargetPlatform.windows));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey("selectionLookupTile")), findsNothing);
      expect(
        find.byKey(const ValueKey("desktopShortcutsCard")),
        findsOneWidget,
      );
      expect(find.text("Alt+F1"), findsOneWidget);

      // Toggle Double Ctrl+C off.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey("settingsDoubleCtrlCTile")),
          matching: find.byType(AppSwitch),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.settings.doubleCtrlCLookup, isFalse);

      // Open hotkey recorder, record Ctrl+Alt+D, and save.
      await tester.tap(find.byKey(const ValueKey("settingsSummonHotkeyTile")));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey("hotkeyRecorderPreview")),
        findsOneWidget,
      );
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.controlLeft,
        platform: "windows",
      );
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.altLeft,
        platform: "windows",
      );
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.keyD,
        platform: "windows",
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD, platform: "windows");
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.altLeft,
        platform: "windows",
      );
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.controlLeft,
        platform: "windows",
      );
      await tester.pumpAndSettle();
      expect(find.text("Ctrl+Alt+D"), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey("hotkeySaveBtn")));
      await tester.pumpAndSettle();
      expect(store.settings.summonHotkey, "Ctrl+Alt+D");
      expect(find.text("Ctrl+Alt+D"), findsOneWidget);
    },
  );

  testWidgets(
    "External summon and lookup events switch to LookupPage and act immediately",
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      const library = Library(
        dictionaries: [DictionaryEntry(id: "demo", name: "Demo")],
        presets: [
          Preset(
            id: "de",
            name: "德语查词",
            dictionaryIds: ["demo"],
            rule: PresetRule(kind: PresetTextKind.word, language: "de"),
          ),
        ],
      );
      final store = MemoryLibraryStore(library);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wordAnalyzerProvider.overrideWithValue(_analyzer),
            libraryStoreProvider.overrideWithValue(store),
            initialLibraryProvider.overrideWithValue(store.library),
            settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          ],
          child: const DictBundApp(),
        ),
      );

      // Navigate away to Settings tab.
      await tester.tap(find.byKey(const ValueKey("nav_3")));
      await tester.pumpAndSettle();

      // External lookup brings us back to Lookup tab, fills, selects all, and searches.
      DesktopHotkeys.instance.dispatch(const LookupTextEvent("Häusern"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey("searchField")),
      );
      expect(field.controller!.text, "Häusern");
      expect(field.controller!.selection.baseOffset, 0);
      expect(field.controller!.selection.extentOffset, "Häusern".length);

      // Navigate away again, then summon -> switches back to Lookup and selects all text.
      var minimized = 0;
      DesktopHotkeys.instance.onMinimizeForTest = () => minimized++;
      addTearDown(() => DesktopHotkeys.instance.onMinimizeForTest = null);

      await tester.tap(find.byKey(const ValueKey("nav_3")));
      await tester.pumpAndSettle();
      DesktopHotkeys.instance.dispatch(
        const SummonLookupEvent(inForeground: true),
      );
      await tester.pumpAndSettle();
      expect(minimized, 0);
      expect(field.controller!.selection.baseOffset, 0);
      expect(field.controller!.selection.extentOffset, "Häusern".length);

      // Pressing summon again while already focused in search box minimizes the window.
      DesktopHotkeys.instance.dispatch(
        const SummonLookupEvent(inForeground: true),
      );
      await tester.pumpAndSettle();
      expect(minimized, 1);
    },
  );

  testWidgets(
    "Android PopupLookupShell renders half-screen sheet, looks up word, expands and closes",
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      var closed = 0;
      String? expandedWord;
      AndroidBridge.instance.onClosePopupForTest = () => closed++;
      AndroidBridge.instance.onOpenFullAppForTest = (w) => expandedWord = w;
      addTearDown(() {
        AndroidBridge.instance.onClosePopupForTest = null;
        AndroidBridge.instance.onOpenFullAppForTest = null;
      });

      const library = Library(
        dictionaries: [DictionaryEntry(id: "demo", name: "Demo")],
        presets: [
          Preset(
            id: "de",
            name: "德语查词",
            dictionaryIds: ["demo"],
            rule: PresetRule(kind: PresetTextKind.word, language: "de"),
          ),
          Preset(
            id: "de2",
            name: "德语备用",
            dictionaryIds: ["demo"],
            rule: PresetRule(kind: PresetTextKind.word, language: "de"),
          ),
        ],
      );
      final store = MemoryLibraryStore(library);

      DesktopHotkeys.instance.dispatch(const LookupTextEvent("gefangen"));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wordAnalyzerProvider.overrideWithValue(_analyzer),
            libraryStoreProvider.overrideWithValue(store),
            initialLibraryProvider.overrideWithValue(store.library),
            settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          ],
          child: const DictBundApp(popupMode: true),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Half-screen sheet (~66% of 915px) leaves top backdrop visible.
      final sheetSize = tester.getSize(
        find.byKey(const ValueKey("popupSheet")),
      );
      expect(sheetSize.height, inInclusiveRange(550.0, 660.0));
      // One slim bar and no search row, so the result gets the height.
      expect(find.byKey(const ValueKey("searchField")), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey("popupDragHandle"))).height,
        36,
      );
      await tester.tap(find.byKey(const ValueKey("presetPicker")));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text("德语备用").last);
      await tester.pump();
      // The menu closes first, then its route goes away.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text("德语备用"), findsOneWidget);

      // Lying flat there is less room than the usual smallest height.
      tester.view.physicalSize = const Size(800, 220);
      await tester.pump();
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(412, 915);
      await tester.pump();

      // Expand button forwards the current word to the full app.
      await tester.tap(find.byKey(const ValueKey("popupExpandBtn")));
      await tester.pump();
      expect(expandedWord, "gefangen");

      // Tapping top backdrop dismisses the popup.
      await tester.tap(find.byKey(const ValueKey("popupBackdrop")));
      await tester.pump();
      expect(closed, 1);
    },
  );
}
