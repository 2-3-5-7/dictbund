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

  test("parseCssRules splits rules nested in a selector", () {
    const css = """
:where(html:has(#page > article)) {
  /* --- 1. 隐藏 --- */
  /* 顶栏 */
  & header,
  .ad, [title="a & b"] {
    display: none !important;
  }
  /* 边距 */
  margin: 0;
  &:root > .top { color: red; }
  @media (max-width: 640px) {
    > .side { width: 100%; }
  }
}
.plain { color: blue; }
""";
    const page = ":where(html:has(#page > article))";
    final rules = parseCssRules(css);
    expect(
      [for (final r in rules) r.selector],
      [
        "& header",
        ".ad",
        '[title="a & b"]',
        "&",
        "&:root > .top",
        "> .side",
        ".plain",
      ],
    );
    expect(rules[0].comment, "顶栏");
    expect(rules[0].section, "1. 隐藏");
    expect(rules[3].comment, "边距");
    expect(rules[3].body, "margin: 0;");
    expect(rules[5].atRules, [page, "@media (max-width: 640px)"]);
    expect(rules[6].atRules, isEmpty);
    expect(
      [for (final r in rules) resolveNestedSelector(r)],
      [
        ":is($page) header",
        ":is($page) .ad",
        ':is($page) [title="a & b"]',
        ":is($page)",
        ":is($page):root > .top",
        ":is($page) > .side",
        ".plain",
      ],
    );

    final onlyAd = composeDebugCss(rules, {0, 2, 3, 4, 5, 6});
    expect(minifyCss(onlyAd), "$page{.ad{display: none !important;}}");
    // Turning everything back on keeps every rule.
    expect(parseCssRules(composeDebugCss(rules, {})).length, rules.length);

    final header = css.indexOf("header");
    final tokens = tokenizeCssForHighlight(css);
    final token = tokens.firstWhere((t) => t.end > header);
    expect(token.kind, CssTokenKind.selector);
  });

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
}
