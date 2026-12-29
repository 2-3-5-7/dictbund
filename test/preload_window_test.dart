import "package:dictbund/data/library.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/lookup_page.dart";
import "package:dictbund/ui/settings_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/preload_window.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

DictionaryEntry _web(int i) => DictionaryEntry(
  id: "w$i",
  name: "Web $i",
  web: WebDictionaryConfig(urlTemplate: "https://example.com/$i/<word>"),
);

DictionaryEntry _chat(int i) => DictionaryEntry(
  id: "c$i",
  name: "Chat $i",
  web: const WebDictionaryConfig(
    urlTemplate: "https://chat.example.com",
    chat: WebDictionaryChat(inputSelector: "textarea"),
  ),
);

void main() {
  group("computeWebPreloadWindow", () {
    final tenWeb = List.filled(10, DictionaryKind.web);

    test("limit 3 keeps one on each side", () {
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 0, limit: 3),
        [0, 1, 2],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 1, limit: 3),
        [1, 2, 0],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 2, limit: 3),
        [2, 3, 1],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 3, limit: 3),
        [3, 4, 2],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 9, limit: 3),
        [9, 8, 7],
      );
    });

    test("limit 5 moves only once the current one passes the middle", () {
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 0, limit: 5),
        [0, 1, 2, 3, 4],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 2, limit: 5),
        [2, 3, 4, 1, 0],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 3, limit: 5),
        [3, 4, 5, 2, 1],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 9, limit: 5),
        [9, 8, 7, 6, 5],
      );
    });

    test("limit 7 keeps three on each side", () {
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 4, limit: 7),
        [4, 5, 6, 7, 3, 2, 1],
      );
    });

    test("an even limit has one more ahead than behind", () {
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 3, limit: 8),
        [3, 4, 5, 6, 7, 2, 1, 0],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 4, limit: 8),
        [4, 5, 6, 7, 8, 3, 2, 1],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 4, limit: 2),
        [4, 5],
      );
    });

    test("limit 1 keeps only current; limit 0 loads all web dictionaries", () {
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 4, limit: 1),
        [4],
      );
      expect(
        computeWebPreloadWindow(kinds: tenWeb, currentIndex: 2, limit: 0),
        [2, 3, 4, 5, 6, 7, 8, 9, 1, 0],
      );
    });

    test("web and chat share the quota while local and api are excluded", () {
      const mixed = [
        DictionaryKind.chat, // 0
        DictionaryKind.local, // 1
        DictionaryKind.web, // 2
        DictionaryKind.api, // 3
        DictionaryKind.chat, // 4
        DictionaryKind.web, // 5
        DictionaryKind.web, // 6
      ];
      expect(computeWebPreloadWindow(kinds: mixed, currentIndex: 0, limit: 3), [
        0,
        2,
        4,
      ]);
      expect(computeWebPreloadWindow(kinds: mixed, currentIndex: 4, limit: 3), [
        4,
        5,
        2,
      ]);
    });
  });

  group("updateLocalWebViewLru", () {
    final manyLocal = List.filled(10, DictionaryKind.local);

    test(
      "keeps up to N most recently visited local tabs and evicts oldest",
      () {
        var lru = <int>[];
        for (final tab in [0, 1, 2, 3, 4]) {
          lru = updateLocalWebViewLru(
            recent: lru,
            kinds: manyLocal,
            currentIndex: tab,
            limit: defaultMobileLocalWebViewLimit,
            resetQuery: false,
          );
        }
        expect(lru, [4, 3, 2]);

        // Revisiting tab 3 moves it to front without evicting others.
        lru = updateLocalWebViewLru(
          recent: lru,
          kinds: manyLocal,
          currentIndex: 3,
          limit: defaultMobileLocalWebViewLimit,
          resetQuery: false,
        );
        expect(lru, [3, 4, 2]);

        // Desktop limit keeps 5 most recently visited local tabs.
        var desktop = <int>[];
        for (final tab in [0, 1, 2, 3, 4, 5, 6]) {
          desktop = updateLocalWebViewLru(
            recent: desktop,
            kinds: manyLocal,
            currentIndex: tab,
            limit: defaultDesktopLocalWebViewLimit,
            resetQuery: false,
          );
        }
        expect(desktop, [6, 5, 4, 3, 2]);
      },
    );

    test(
      "new query drops non-current local tabs to avoid background reloads",
      () {
        final afterResetOnLocal = updateLocalWebViewLru(
          recent: const [4, 3, 2],
          kinds: manyLocal,
          currentIndex: 3,
          limit: 3,
          resetQuery: true,
        );
        expect(afterResetOnLocal, [3]);

        const mixed = [
          DictionaryKind.web,
          DictionaryKind.local,
          DictionaryKind.local,
        ];
        final afterResetOnWeb = updateLocalWebViewLru(
          recent: const [2, 1],
          kinds: mixed,
          currentIndex: 0,
          limit: 3,
          resetQuery: true,
        );
        expect(afterResetOnWeb, isEmpty);
      },
    );
  });

  test("AppSettings persists webPreloadLimit with platform defaults", () {
    const empty = AppSettings();
    expect(empty.effectiveWebPreloadLimit(mobile: false), 0);
    expect(empty.effectiveWebPreloadLimit(mobile: true), 5);

    final custom = empty.withWebPreloadLimit(5).withDictionaryWidth(200);
    final roundTrip = AppSettings.fromJson(custom.toJson());
    expect(roundTrip.webPreloadLimit, 5);
    expect(roundTrip.dictionaryWidth, 200);
    expect(roundTrip.effectiveWebPreloadLimit(mobile: true), 5);

    final unlimited = custom.withWebPreloadLimit(0);
    expect(AppSettings.fromJson(unlimited.toJson()).webPreloadLimit, 0);
  });

  testWidgets(
    "ResultTabs shares staggered preloading and eviction across web and AI web chat tabs",
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      final dicts = [_chat(0), _chat(1), _web(2), _web(3), _web(4), _web(5)];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale("zh", "CN"),
            supportedLocales: const [Locale("zh", "CN"), Locale("en")],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(Palette.light),
            home: Scaffold(
              body: ResultTabs(
                query: "Haus",
                dictionaries: dicts,
                webPreloadLimit: 3,
                onLookup: (_) {},
              ),
            ),
          ),
        ),
      );

      Set<String> mountedIds() => tester
          .widgetList<WebDictionaryPage>(
            find.byType(WebDictionaryPage, skipOffstage: false),
          )
          .map((w) => w.dictionary.id)
          .toSet();

      // At 0ms, only current tab (c0) is mounted immediately.
      expect(mountedIds(), {"c0"});

      // After 250ms of staggered preloading, c0, c1, w2 are mounted together within quota 3.
      await tester.pump(const Duration(milliseconds: 250));
      expect(mountedIds(), {"c0", "c1", "w2"});
      expect(find.byKey(const ValueKey("webStatus_loading")), findsNWidgets(3));

      // Switch to Web 2 -> window becomes [c1, w2, w3], evicting c0 and preloading w3.
      await tester.tap(find.text("Web 2"));
      await tester.pump();
      expect(mountedIds(), {"c1", "w2"});
      await tester.pump(const Duration(milliseconds: 120));
      expect(mountedIds(), {"c1", "w2", "w3"});

      // Switch to Web 5 -> window becomes [w3, w4, w5], evicting c1 and w2.
      await tester.tap(find.text("Web 5"));
      await tester.pump(const Duration(milliseconds: 250));
      expect(mountedIds(), {"w3", "w4", "w5"});
    },
  );

  testWidgets("a banner above a page does not build the page anew", (
    tester,
  ) async {
    Future<State> pump(Widget? banner) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: BannerAbove(banner: banner, child: const TextField()),
          ),
        ),
      );
      return tester.state(find.byType(TextField));
    }

    final before = await pump(null);
    await tester.enterText(find.byType(TextField), "0123");
    expect(await pump(const Text("banner")), same(before));
    expect(find.text("banner"), findsOneWidget);
    expect(await pump(null), same(before));
    expect(find.text("0123"), findsOneWidget);
  });

  testWidgets("SettingsPage updates webPreloadLimit in settings store", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    final store = MemorySettingsStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(store),
          initialSettingsProvider.overrideWithValue(store.settings),
        ],
        child: MaterialApp(
          locale: const Locale("zh", "CN"),
          supportedLocales: const [Locale("zh", "CN"), Locale("en")],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildTheme(Palette.light)
              .copyWith(platform: TargetPlatform.windows),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("全部（不限制）"), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey("webPreloadLimitTile")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("5 本"));
    await tester.pumpAndSettle();
    expect(store.settings.webPreloadLimit, 5);
    expect(find.text("5 本"), findsOneWidget);
  });
}
