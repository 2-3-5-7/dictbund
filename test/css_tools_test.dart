import "package:dictbund/data/builtin.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/ui/css_code_controller.dart";
import "package:dictbund/web/css_tools.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  test("minifyCss strips comments and preserves required CSS spaces", () {
    const css = """
/* 顶部说明 */
@media screen and (max-width: 768px) {
  /* 隐藏桌面端 */
  .a > .b,
  [class*=" ext-quelle"] {
    width: calc(100% - 300px); /* 保留运算符空格 */
    content: "/* 字符串里的注释保留 */";
  }
}
""";
    final compact = minifyCss(css);
    expect(compact, isNot(contains("顶部说明")));
    expect(compact, isNot(contains("隐藏桌面端")));
    expect(compact, contains("@media screen and (max-width: 768px){"));
    expect(compact, contains('[class*=" ext-quelle"]'));
    expect(compact, contains("calc(100% - 300px)"));
    expect(compact, contains('"/* 字符串里的注释保留 */"'));
  });

  test(
    "parseCssRules splits multi-selector blocks with comments and at-rules",
    () {
      const css = """
@scope (html:has(body > main > #main_content article)) {
  /* === 1. 隐藏元素 === */
  .share-button, /* 分享按钮 */
  #share-modal { /* 分享弹窗 */
    display: none !important;
  }

  @media screen and (min-width: 640px) {
    /* 两列布局 */
    .columns2 {
      column-count: 2 !important;
    }
  }
}
""";
      final rules = parseCssRules(css);
      expect(rules.length, 3);
      expect(rules[0].selector, ".share-button");
      expect(rules[0].comment, "分享按钮");
      expect(rules[0].section, "1. 隐藏元素");
      expect(rules[0].atRules, [
        "@scope (html:has(body > main > #main_content article))",
      ]);
      expect(rules[1].selector, "#share-modal");
      expect(rules[1].comment, "分享弹窗");
      expect(rules[2].selector, ".columns2");
      expect(rules[2].comment, "两列布局");
      expect(rules[2].atRules.length, 2);

      // Reconstruct with only rule 1 enabled.
      final onlyModal = composeDebugCss(rules, {0, 2});
      expect(
        onlyModal,
        contains("@scope (html:has(body > main > #main_content article))"),
      );
      expect(onlyModal, contains("#share-modal"));
      expect(onlyModal, isNot(contains(".share-button")));
      expect(onlyModal, isNot(contains("@media")));
    },
  );

  test(
    "toggleCssLineComments handles existing inline and block comments safely",
    () {
      const original = "/* 标题 */\n.a, /* 隐藏 A */\n.b { display: none; }";
      final all = TextSelection(baseOffset: 0, extentOffset: original.length);
      final commented = toggleCssLineComments(original, all);
      // Every non-empty line is a valid, non-nested CSS comment.
      expect(minifyCss(commented.text), isEmpty);
      // Toggling again restores the exact original text.
      final restored = toggleCssLineComments(
        commented.text,
        commented.selection,
      );
      expect(restored.text, original);
    },
  );

  test(
    "all built-in web dictionaries have Chinese comments and parse cleanly",
    () {
      final builtins = builtInDictionaries().where(
        (d) => d.config.css.isNotEmpty,
      );
      expect(builtins.length, greaterThanOrEqualTo(15));
      for (final d in builtins) {
        expect(d.config.css, contains("/*"), reason: d.name);
        // Comments should be on separate lines rather than padded with long space runs.
        expect(d.config.css, isNot(contains("   /*")), reason: d.name);
        final rules = parseCssRules(d.config.css);
        expect(rules, isNotEmpty, reason: d.name);
        // Every parsed rule should compose back to valid non-empty CSS.
        expect(composeDebugCss(rules, const {}), isNotEmpty, reason: d.name);
      }
    },
  );

  test(
    "tokenizeCssForHighlight covers text exactly and distinguishes CSS tokens",
    () {
      const sample = """
/* --- 1. 隐藏 --- */
@scope (html:has(article)) {
  /* 隐藏顶栏 */
  header[data-role="top"] {
    display: none !important;
  }
}
""";
      final tokens = tokenizeCssForHighlight(sample);
      final rebuilt = StringBuffer();
      var cursor = 0;
      for (final t in tokens) {
        expect(t.start, cursor);
        expect(t.end, greaterThan(t.start));
        rebuilt.write(sample.substring(t.start, t.end));
        cursor = t.end;
      }
      expect(cursor, sample.length);
      expect(rebuilt.toString(), sample);

      final kinds = {for (final t in tokens) t.kind};
      expect(
        kinds,
        containsAll([
          CssTokenKind.bannerComment,
          CssTokenKind.comment,
          CssTokenKind.atRule,
          CssTokenKind.selector,
          CssTokenKind.string,
          CssTokenKind.property,
          CssTokenKind.value,
          CssTokenKind.important,
          CssTokenKind.punctuation,
        ]),
      );
    },
  );

  test("upgradeBuiltinCss migrates unchanged minified built-ins only", () {
    final library = addBuiltIns(Library.empty).library;
    final pons = library.dictionaries.firstWhere(
      (d) => d.name == "PONS (DE-EN)",
    );
    final dwds = library.dictionaries.firstWhere(
      (d) => d.name == "DWDS (DE-DE)",
    );
    final oldLibrary = library
        .updateDictionary(
          pons.copyWith(web: pons.web!.copyWith(css: minifyCss(pons.web!.css))),
        )
        .updateDictionary(
          dwds.copyWith(web: dwds.web!.copyWith(css: "body { color: red; }")),
        );

    final upgraded = upgradeBuiltinCss(oldLibrary);
    expect(upgraded.dictionary(pons.id)!.web!.css, pons.web!.css);
    expect(upgraded.dictionary(dwds.id)!.web!.css, "body { color: red; }");
  });
}
