// Warm cream-paper syntax highlighting for CSS editing, matched to DictBund's
// Palette so comments and CSS tokens stand apart without visual clash.

import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/css_tools.dart";
import "package:material_ui/material_ui.dart";

/// Color scheme for CSS tokens tuned for DictBund's warm paper surface.
class CssHighlightPalette {
  final Color comment;
  final Color bannerComment;
  final Color atRule;
  final Color selector;
  final Color property;
  final Color value;
  final Color string;
  final Color important;
  final Color punctuation;

  const CssHighlightPalette({
    required this.comment,
    required this.bannerComment,
    required this.atRule,
    required this.selector,
    required this.property,
    required this.value,
    required this.string,
    required this.important,
    required this.punctuation,
  });

  static const warmLight = CssHighlightPalette(
    comment: Color(0xFF72856A),
    bannerComment: Color(0xFF5B6E54),
    atRule: Color(0xFF884B73),
    selector: Color(0xFF9F4325),
    property: Color(0xFF2E5E6E),
    value: Color(0xFF3B2A20),
    string: Color(0xFF8C6A24),
    important: Color(0xFFBF5B3A),
    punctuation: Color(0xFF8E7C6D),
  );
}

enum CssTokenKind {
  comment,
  bannerComment,
  atRule,
  selector,
  property,
  value,
  string,
  important,
  punctuation,
}

typedef CssHighlightToken = ({int start, int end, CssTokenKind kind});

const _containerAtRules = {
  "@media",
  "@scope",
  "@supports",
  "@layer",
  "@container",
  "@document",
};

/// Tokenizes [css] into contiguous, non-overlapping spans covering the entire
/// string `[0, css.length)` so TextField cursor and selection offsets stay exact.
List<CssHighlightToken> tokenizeCssForHighlight(String css) {
  final tokens = <CssHighlightToken>[];
  final n = css.length;
  if (n == 0) return tokens;

  void add(int start, int end, CssTokenKind kind) {
    if (end <= start) return;
    if (tokens.isNotEmpty &&
        tokens.last.kind == kind &&
        tokens.last.end == start) {
      tokens[tokens.length - 1] = (
        start: tokens.last.start,
        end: end,
        kind: kind,
      );
    } else {
      tokens.add((start: start, end: end, kind: kind));
    }
  }

  final blockIsContainer = <bool>[];
  var pendingContainerAtRule = false;
  var inDeclarationValue = false;

  bool inDeclarations() =>
      blockIsContainer.isNotEmpty && !blockIsContainer.last;

  var i = 0;
  while (i < n) {
    final c = css[i];

    // Comments: /* ... */ (handles unclosed comments while typing).
    if (c == "/" && i + 1 < n && css[i + 1] == "*") {
      final start = i;
      i += 2;
      while (i + 1 < n && !(css[i] == "*" && css[i + 1] == "/")) {
        i++;
      }
      i = i + 1 < n ? i + 2 : n;
      final text = css.substring(start, i);
      final isBanner = text.contains("---") || text.contains("===");
      add(
        start,
        i,
        isBanner ? CssTokenKind.bannerComment : CssTokenKind.comment,
      );
      continue;
    }

    // Quoted strings: "..." or '...'.
    if (c == '"' || c == "'") {
      final start = i;
      final quote = c;
      i++;
      while (i < n) {
        final ch = css[i];
        i++;
        if (ch == r"\" && i < n) {
          i++;
          continue;
        }
        if (ch == quote) break;
      }
      add(start, i, CssTokenKind.string);
      continue;
    }

    // Structural punctuation.
    if (c == "{") {
      add(i, i + 1, CssTokenKind.punctuation);
      blockIsContainer.add(
        pendingContainerAtRule || cssBlockHasNestedRules(css, i),
      );
      pendingContainerAtRule = false;
      inDeclarationValue = false;
      i++;
      continue;
    }
    if (c == "}") {
      add(i, i + 1, CssTokenKind.punctuation);
      if (blockIsContainer.isNotEmpty) blockIsContainer.removeLast();
      inDeclarationValue = false;
      pendingContainerAtRule = false;
      i++;
      continue;
    }
    if (c == ";") {
      add(i, i + 1, CssTokenKind.punctuation);
      inDeclarationValue = false;
      pendingContainerAtRule = false;
      i++;
      continue;
    }

    if (inDeclarations()) {
      if (c == ":" && !inDeclarationValue) {
        add(i, i + 1, CssTokenKind.punctuation);
        inDeclarationValue = true;
        i++;
        continue;
      }
      if (inDeclarationValue &&
          c == "!" &&
          i + 10 <= n &&
          css.substring(i, i + 10).toLowerCase() == "!important") {
        add(i, i + 10, CssTokenKind.important);
        i += 10;
        continue;
      }
      if (c == "," || c == "(" || c == ")") {
        add(i, i + 1, CssTokenKind.punctuation);
        i++;
        continue;
      }
      add(
        i,
        i + 1,
        inDeclarationValue ? CssTokenKind.value : CssTokenKind.property,
      );
      i++;
      continue;
    }

    // Outside declaration blocks: @at-rules and selectors.
    if (c == "@") {
      final start = i;
      i++;
      while (i < n && RegExp(r"[a-zA-Z0-9_-]").hasMatch(css[i])) {
        i++;
      }
      final word = css.substring(start, i).toLowerCase();
      if (_containerAtRules.contains(word)) {
        pendingContainerAtRule = true;
      }
      add(start, i, CssTokenKind.atRule);
      continue;
    }
    if (c == ",") {
      add(i, i + 1, CssTokenKind.punctuation);
      i++;
      continue;
    }
    add(i, i + 1, CssTokenKind.selector);
    i++;
  }

  return tokens;
}

/// A [TextEditingController] that renders CSS with theme-matched highlighting
/// while preserving native selection, IME composing, and editing behavior.
class CssCodeEditingController extends TextEditingController {
  final CssHighlightPalette colors;

  CssCodeEditingController({
    super.text,
    this.colors = CssHighlightPalette.warmLight,
  });

  TextStyle _styleFor(CssTokenKind kind, TextStyle? base) {
    final color = switch (kind) {
      CssTokenKind.comment => colors.comment,
      CssTokenKind.bannerComment => colors.bannerComment,
      CssTokenKind.atRule => colors.atRule,
      CssTokenKind.selector => colors.selector,
      CssTokenKind.property => colors.property,
      CssTokenKind.value => colors.value,
      CssTokenKind.string => colors.string,
      CssTokenKind.important => colors.important,
      CssTokenKind.punctuation => colors.punctuation,
    };
    final weight = switch (kind) {
      CssTokenKind.bannerComment ||
      CssTokenKind.atRule ||
      CssTokenKind.important => FontWeight.w600,
      _ => base?.fontWeight,
    };
    return (base ?? const TextStyle()).copyWith(
      color: color,
      fontWeight: weight,
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final source = text;
    if (source.isEmpty) {
      return TextSpan(style: style, text: "");
    }
    final composing =
        withComposing &&
            value.isComposingRangeValid &&
            !value.composing.isCollapsed
        ? value.composing
        : null;
    final tokens = tokenizeCssForHighlight(source);
    final children = <InlineSpan>[];

    void emitRange(int start, int end, TextStyle spanStyle) {
      if (end <= start) return;
      if (composing == null ||
          end <= composing.start ||
          start >= composing.end) {
        children.add(
          TextSpan(text: source.substring(start, end), style: spanStyle),
        );
        return;
      }
      final cStart = start > composing.start ? start : composing.start;
      final cEnd = end < composing.end ? end : composing.end;
      if (start < cStart) {
        children.add(
          TextSpan(text: source.substring(start, cStart), style: spanStyle),
        );
      }
      children.add(
        TextSpan(
          text: source.substring(cStart, cEnd),
          style: spanStyle.copyWith(decoration: TextDecoration.underline),
        ),
      );
      if (cEnd < end) {
        children.add(
          TextSpan(text: source.substring(cEnd, end), style: spanStyle),
        );
      }
    }

    final fallbackBase = (style ?? const TextStyle()).copyWith(
      color: Palette.of(context).ink,
    );
    for (final token in tokens) {
      emitRange(token.start, token.end, _styleFor(token.kind, fallbackBase));
    }
    return TextSpan(style: fallbackBase, children: children);
  }
}
