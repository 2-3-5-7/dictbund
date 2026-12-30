import "dart:convert";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/ui/css_workbench.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/css_preview.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter_inappwebview/flutter_inappwebview.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

class _Browser extends Fake implements InAppWebViewController {
  final scripts = <String>[];
  List<int> nextCounts = const [];
  bool opened = false;

  @override
  dynamic noSuchMethod(Invocation call) {
    switch (call.memberName) {
      case #evaluateJavascript:
        final src = call.namedArguments[#source] as String;
        scripts.add(src);
        if (src.contains("querySelectorAll")) {
          return Future<dynamic>.value(jsonEncode(nextCounts));
        }
        return Future<dynamic>.value(true);
      case #openDevTools:
        opened = true;
        return Future<dynamic>.value();
      default:
        return super.noSuchMethod(call);
    }
  }
}

void main() {
  testWidgets(
    "CSS updates are debounced, minified, cleared and replayed after navigation",
    (tester) async {
      final web = _Browser()..nextCounts = [2];
      final preview = CssPreview("/* 隐藏标题 */\nbody { color: red; }")
        ..attach(web);
      await preview.loaded();
      List<String> styleScripts() =>
          web.scripts.where((s) => s.contains("dictbund-css")).toList();
      expect(styleScripts().single, contains("body{color: red;}"));
      expect(styleScripts().single, isNot(contains("隐藏标题")));
      expect(preview.matchCounts[0], 2);

      preview.edit("old");
      preview.edit("/* 绿色 */\nbody { color: green; }");
      await tester.pump(const Duration(milliseconds: 165));
      expect(styleScripts().length, 2);
      expect(styleScripts().last, contains("body{color: green;}"));

      preview.toggle();
      expect(styleScripts().last, contains('var css = "";'));

      preview.loading();
      expect(preview.matchCounts, isEmpty);
      preview.edit("a { color: blue; }");
      await tester.pump(const Duration(milliseconds: 165));
      expect(styleScripts().length, 3);

      web.nextCounts = [5];
      await preview.loaded();
      preview.toggle();
      expect(styleScripts().last, contains("a{color: blue;}"));

      preview.edit("");
      await tester.pump(const Duration(milliseconds: 165));
      expect(styleScripts().last, contains('var css = "";'));
      preview.dispose();
    },
  );

  test(
    "individual rules, sections, disable-all, invert and DevTools work live",
    () async {
      const sample = """
/* === 1. 隐藏 === */
.ad, /* 广告 */
.banner { /* 横幅 */
  display: none !important;
}
/* === 2. 排版 === */
main { padding-top: 35px !important; }
""";
      final web = _Browser()..nextCounts = [3, 0, 1];
      final preview = CssPreview(sample)..attach(web);
      await preview.loaded();

      expect(preview.rules.length, 3);
      expect(preview.matchCounts, {0: 3, 1: 0, 2: 1});

      // Disable all -> empty CSS applied immediately.
      preview.disableAllRules();
      expect(preview.allRulesDisabled, isTrue);
      expect(preview.activeCss, isEmpty);
      expect(web.scripts.last, contains('var css = "";'));

      // Enable only the second rule -> only .banner takes effect.
      preview.toggleRule(1);
      expect(preview.enabledRuleCount, 1);
      expect(preview.activeCss, ".banner{display: none !important;}");

      // Invert -> 0 and 2 enabled, 1 disabled.
      preview.invertRules();
      expect(preview.isRuleEnabled(0), isTrue);
      expect(preview.isRuleEnabled(1), isFalse);
      expect(preview.isRuleEnabled(2), isTrue);
      expect(preview.activeCss, contains(".ad{"));
      expect(preview.activeCss, isNot(contains(".banner")));
      expect(preview.activeCss, contains("main{"));

      // Section toggle.
      preview.setSectionEnabled("1. 隐藏", false);
      expect(preview.isRuleEnabled(0), isFalse);
      expect(preview.isRuleEnabled(1), isFalse);
      expect(preview.isRuleEnabled(2), isTrue);

      preview.enableAllRules();
      expect(preview.allRulesEnabled, isTrue);

      await preview.devTools();
      expect(web.opened, isTrue);
      preview.dispose();
    },
  );

  test("ad-block stylesheet uses zero specificity and precedes user CSS", () {
    final adCss = webDictionaryAdBlockCss();
    expect(adCss, startsWith(":where("));
    expect(adCss, contains("display: none !important;"));
    final script = webDictionaryStyleScript(
      adCss,
      id: "dictbund-adblock",
      beforeId: "dictbund-css",
    );
    expect(script, contains('var beforeId = "dictbund-css";'));
    expect(script, contains("head.insertBefore(style, anchor)"));
  });

  testWidgets(
    "CssWorkbench shows rule switcher, temp ad-block toggle, code comment toggle and no element picker",
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localesTestValue = const [Locale("zh", "CN")];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      const entry = DictionaryEntry(
        id: "demo",
        name: "Demo Dict",
        web: WebDictionaryConfig(
          urlTemplate: "https://example.com/<word>",
          css: "/* === 1. 隐藏 === */\n.ad, /* 广告 */\n.nav { display: none !important; }",
          adBlock: true,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale("zh", "CN"),
            supportedLocales: const [Locale("zh", "CN"), Locale("en")],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(Palette.light),
            home: const CssWorkbench(
              dictionary: entry,
              word: "Haus",
              fromForm: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Element picker is gone.
      expect(find.text("选取元素"), findsNothing);
      // Rules tab shows both split selectors and their comment.
      expect(find.text("规则排查 (2/2)"), findsOneWidget);
      expect(find.text(".ad"), findsOneWidget);
      expect(find.text("广告"), findsOneWidget);
      expect(find.text(".nav"), findsOneWidget);

      // Disable all -> 0/2 enabled.
      await tester.tap(find.byKey(const ValueKey("cssDisableAll")));
      await tester.pump();
      expect(find.text("规则排查 (0/2)"), findsOneWidget);

      // Temporary ad-block toggle uses unified OutlinedButton + Semantics.
      final adBtn = find.byKey(const ValueKey("cssAdBlockToggle"));
      expect(adBtn, findsOneWidget);
      expect(
        tester
            .widget<Semantics>(
              find.ancestor(of: adBtn, matching: find.byType(Semantics)).first,
            )
            .properties
            .toggled,
        isTrue,
      );
      await tester.tap(adBtn);
      await tester.pump();
      expect(
        tester
            .widget<Semantics>(
              find.ancestor(of: adBtn, matching: find.byType(Semantics)).first,
            )
            .properties
            .toggled,
        isFalse,
      );

      // Switch to Code tab -> muted banner and comment toggle visible.
      await tester.tap(find.text("代码编辑"));
      await tester.pump();
      expect(find.byKey(const ValueKey("cssCommentToggle")), findsOneWidget);
      expect(find.text("规则排查中已临时停用 2 条规则"), findsOneWidget);
    },
  );
}
