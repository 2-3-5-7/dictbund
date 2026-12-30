// Parsing, minifying and commenting helpers for web-dictionary CSS.

import "package:flutter/services.dart";

/// Strips CSS comments and collapses whitespace for compact runtime injection,
/// while preserving quoted strings and spaces required by CSS syntax
/// (descendant combinators, `calc(...)`, `@media ... and (...)`).
String minifyCss(String css) {
  final out = StringBuffer();
  final n = css.length;
  var i = 0;
  var pendingSpace = false;
  int? lastCode;

  void emit(String s) {
    if (s.isEmpty) return;
    out.write(s);
    lastCode = s.codeUnitAt(s.length - 1);
  }

  void writeSpaceIfNeeded(String nextChar) {
    if (!pendingSpace || lastCode == null) {
      pendingSpace = false;
      return;
    }
    const noSpaceAround = {0x7B, 0x7D, 0x3B, 0x2C}; // { } ; ,
    final nextCode = nextChar.codeUnitAt(0);
    if (!noSpaceAround.contains(lastCode) &&
        !noSpaceAround.contains(nextCode)) {
      emit(" ");
    }
    pendingSpace = false;
  }

  while (i < n) {
    final c = css[i];
    if (c == "/" && i + 1 < n && css[i + 1] == "*") {
      i += 2;
      while (i + 1 < n && !(css[i] == "*" && css[i + 1] == "/")) {
        i++;
      }
      i = i + 1 < n ? i + 2 : n;
      pendingSpace = true;
      continue;
    }
    if (c == '"' || c == "'") {
      writeSpaceIfNeeded(c);
      final quote = c;
      emit(c);
      i++;
      while (i < n) {
        final ch = css[i];
        emit(ch);
        i++;
        if (ch == r"\" && i < n) {
          emit(css[i]);
          i++;
          continue;
        }
        if (ch == quote) break;
      }
      continue;
    }
    if (c == " " || c == "\t" || c == "\n" || c == "\r" || c == "\f") {
      pendingSpace = true;
      i++;
      continue;
    }
    writeSpaceIfNeeded(c);
    emit(c);
    i++;
  }
  return out.toString().trim();
}

/// Normalizes [css] into a canonical form for semantic equality checks
/// (ignoring comments, whitespace differences and optional trailing `;`).
String normalizeCssForCompare(String css) {
  final compact = minifyCss(css);
  final out = StringBuffer();
  final n = compact.length;
  var i = 0;
  while (i < n) {
    final c = compact[i];
    if (c == '"' || c == "'") {
      final end = _skipString(compact, i, n);
      out.write(compact.substring(i, end));
      i = end;
      continue;
    }
    if (c == ";" && i + 1 < n && compact[i + 1] == "}") {
      i++;
      continue;
    }
    if (c == " " &&
        i + 1 < n &&
        const {">", "~", "+", "!", ":", ")", "]"}.contains(compact[i + 1])) {
      i++;
      continue;
    }
    if (c == " " &&
        i > 0 &&
        const {">", "~", "+", "!", ":", "(", "["}.contains(compact[i - 1])) {
      i++;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// One toggleable CSS item extracted from a stylesheet.
///
/// Comma-separated selector lists (such as a shared `display: none !important;`
/// block) are split into individual items so each selector can be toggled and
/// checked against the live page on its own.
class CssDebugRule {
  final int id;

  /// The single selector (or at-rule header for [isAtRuleLeaf]).
  final String selector;

  /// Short human summary of the declarations, e.g. `display: none`.
  final String declarationSummary;

  /// Comment-stripped declaration block body (or full at-rule text when
  /// [isAtRuleLeaf] is true).
  final String body;

  /// Section title extracted from the nearest preceding banner comment.
  final String? section;

  /// Nearest explanatory comment for this selector or rule.
  final String? comment;

  /// Enclosing conditional/scope at-rule headers in outer-to-inner order. A
  /// selector that has other rules nested in it counts as one of them.
  final List<String> atRules;

  /// Character span of this selector in the original CSS text.
  final int startOffset;
  final int endOffset;

  /// True for non-style at-rules such as `@keyframes`, `@font-face`, `@import`.
  final bool isAtRuleLeaf;

  const CssDebugRule({
    required this.id,
    required this.selector,
    required this.declarationSummary,
    required this.body,
    required this.section,
    required this.comment,
    required this.atRules,
    required this.startOffset,
    required this.endOffset,
    this.isAtRuleLeaf = false,
  });

  /// Stable identity key for keeping muted state across small edits.
  String get stableKey => "${atRules.join(" > ")}|$selector|$body";
}

/// Parses [css] into individual toggleable [CssDebugRule] items in cascade order.
List<CssDebugRule> parseCssRules(String css) {
  final parser = _CssParser(css);
  parser.parseBlock(0, css.length, const []);
  return parser.rules;
}

/// Rebuilds valid CSS containing only the rules whose [CssDebugRule.id] is not
/// in [disabledIds], preserving original cascade order and `@media` / `@scope`
/// wrappers.
String composeDebugCss(List<CssDebugRule> rules, Set<int> disabledIds) {
  final active = [
    for (final r in rules)
      if (!disabledIds.contains(r.id)) r,
  ];
  if (active.isEmpty) return "";

  final out = StringBuffer();
  final openAtRules = <String>[];

  void closeTo(int depth) {
    while (openAtRules.length > depth) {
      out.write("}\n");
      openAtRules.removeLast();
    }
  }

  for (final rule in active) {
    var common = 0;
    while (common < openAtRules.length &&
        common < rule.atRules.length &&
        openAtRules[common] == rule.atRules[common]) {
      common++;
    }
    closeTo(common);
    for (var i = common; i < rule.atRules.length; i++) {
      out.write("${rule.atRules[i]} {\n");
      openAtRules.add(rule.atRules[i]);
    }
    if (rule.isAtRuleLeaf) {
      out.write("${rule.body}\n");
    } else {
      out.write("${rule.selector} { ${rule.body} }\n");
    }
  }
  closeTo(0);
  return out.toString().trim();
}

/// Whether the block opened at [openBrace] has other blocks nested in it.
bool cssBlockHasNestedRules(String css, int openBrace) {
  var i = openBrace + 1;
  while (i < css.length) {
    final c = css[i];
    if (c == "/" && i + 1 < css.length && css[i + 1] == "*") {
      i = _skipComment(css, i, css.length);
      continue;
    }
    if (c == '"' || c == "'") {
      i = _skipString(css, i, css.length);
      continue;
    }
    if (c == "{") return true;
    if (c == "}") return false;
    i++;
  }
  return false;
}

/// The selector of [rule] written out in full, without CSS nesting, so it can
/// be used in `querySelectorAll`.
String resolveNestedSelector(CssDebugRule rule) {
  String? parent;
  for (final header in rule.atRules) {
    if (header.startsWith("@")) continue;
    parent = parent == null ? header : _nestSelector(parent, header);
  }
  return parent == null ? rule.selector : _nestSelector(parent, rule.selector);
}

/// Replaces `&` in [selector] with [parent]. A part of the list without `&`
/// means a descendant of [parent].
String _nestSelector(String parent, String selector) {
  final parts = <String>[];
  final part = StringBuffer();
  var hasParent = false;
  var depth = 0;

  void flush() {
    final text = part.toString().trim();
    if (text.isNotEmpty) parts.add(hasParent ? text : ":is($parent) $text");
    part.clear();
    hasParent = false;
  }

  var i = 0;
  while (i < selector.length) {
    final c = selector[i];
    if (c == '"' || c == "'") {
      final end = _skipString(selector, i, selector.length);
      part.write(selector.substring(i, end));
      i = end;
      continue;
    }
    if (c == "(" || c == "[") depth++;
    if (c == ")" || c == "]") depth--;
    if (c == "," && depth == 0) {
      flush();
    } else if (c == "&") {
      hasParent = true;
      part.write(":is($parent)");
    } else {
      part.write(c);
    }
    i++;
  }
  flush();
  return parts.join(", ");
}

/// Extracts the root selector from a `@scope (<root>)` at-rule header, or null.
String? extractScopeRoot(String atRuleHeader) {
  final trimmed = atRuleHeader.trim();
  if (!trimmed.toLowerCase().startsWith("@scope")) return null;
  final open = trimmed.indexOf("(");
  if (open < 0) return null;
  var depth = 0;
  for (var i = open; i < trimmed.length; i++) {
    final c = trimmed[i];
    if (c == '"' || c == "'") {
      i = _skipString(trimmed, i, trimmed.length) - 1;
      continue;
    }
    if (c == "(") {
      depth++;
    } else if (c == ")") {
      depth--;
      if (depth == 0) {
        final inner = trimmed.substring(open + 1, i).trim();
        return inner.isEmpty ? null : inner;
      }
    }
  }
  return null;
}

/// Toggles CSS comments for the lines covered by [selection] (`Ctrl+/`).
///
/// Inner `/*` and `*/` sequences are escaped reversibly (`/\*` and `*\/`) so
/// commenting out CSS that already contains comments never produces broken
/// nested comments, and toggling again restores the exact original text.
TextEditingValue toggleCssLineComments(String text, TextSelection selection) {
  final start = selection.isValid ? selection.start.clamp(0, text.length) : 0;
  final end = selection.isValid ? selection.end.clamp(0, text.length) : 0;
  final lo = start <= end ? start : end;
  final hi = start <= end ? end : start;

  final lineStart = lo == 0 ? 0 : text.lastIndexOf("\n", lo - 1) + 1;
  var effectiveHi = hi;
  if (effectiveHi > lo && effectiveHi > 0 && text[effectiveHi - 1] == "\n") {
    effectiveHi--;
  }
  final nextNewline = text.indexOf("\n", effectiveHi);
  final lineEnd = nextNewline < 0 ? text.length : nextNewline;

  final block = text.substring(lineStart, lineEnd);
  final lines = block.split("\n");

  // Case 1: whole block is a single /* ... */ comment without inner */.
  final trimmedBlock = block.trim();
  if (_isSingleWrappedComment(trimmedBlock) && lines.length > 1) {
    final unwrapped = _unwrapSingleComment(block);
    final nextText = text.replaceRange(lineStart, lineEnd, unwrapped);
    return TextEditingValue(
      text: nextText,
      selection: TextSelection(
        baseOffset: lineStart,
        extentOffset: lineStart + unwrapped.length,
      ),
    );
  }

  // Case 2: line-by-line toggle.
  final nonEmpty = [
    for (final line in lines)
      if (line.trim().isNotEmpty) line,
  ];
  final allCommented =
      nonEmpty.isNotEmpty &&
      nonEmpty.every((line) => _isSingleWrappedComment(line.trim()));

  final updatedLines = <String>[
    for (final line in lines)
      if (line.trim().isEmpty)
        line
      else if (allCommented)
        _uncommentLine(line)
      else
        _commentLine(line),
  ];

  final replacement = updatedLines.join("\n");
  final nextText = text.replaceRange(lineStart, lineEnd, replacement);
  final nextSelection = selection.isCollapsed
      ? TextSelection.collapsed(
          offset: (lineStart + replacement.length).clamp(0, nextText.length),
        )
      : TextSelection(
          baseOffset: lineStart,
          extentOffset: lineStart + replacement.length,
        );
  return TextEditingValue(text: nextText, selection: nextSelection);
}

bool _isSingleWrappedComment(String trimmed) {
  if (!trimmed.startsWith("/*") ||
      !trimmed.endsWith("*/") ||
      trimmed.length < 4) {
    return false;
  }
  final firstClose = trimmed.indexOf("*/", 2);
  return firstClose == trimmed.length - 2;
}

String _unwrapSingleComment(String block) {
  final open = block.indexOf("/*");
  final close = block.lastIndexOf("*/");
  var inner = block.substring(open + 2, close);
  if (inner.startsWith(" ")) inner = inner.substring(1);
  if (inner.endsWith(" ")) inner = inner.substring(0, inner.length - 1);
  return block.substring(0, open) +
      _unescapeCommentDelimiters(inner) +
      block.substring(close + 2);
}

String _commentLine(String line) {
  final indentMatch = RegExp(r"^[ \t]*").firstMatch(line);
  final indent = indentMatch?.group(0) ?? "";
  final content = line.substring(indent.length);
  return "$indent/* ${_escapeCommentDelimiters(content)} */";
}

String _uncommentLine(String line) {
  final indentMatch = RegExp(r"^[ \t]*").firstMatch(line);
  final indent = indentMatch?.group(0) ?? "";
  final trimmed = line.substring(indent.length).trimRight();
  var inner = trimmed.substring(2, trimmed.length - 2);
  if (inner.startsWith(" ")) inner = inner.substring(1);
  if (inner.endsWith(" ")) inner = inner.substring(0, inner.length - 1);
  return "$indent${_unescapeCommentDelimiters(inner)}";
}

String _escapeCommentDelimiters(String text) =>
    text.replaceAll("/*", r"/\*").replaceAll("*/", r"*\/");

String _unescapeCommentDelimiters(String text) =>
    text.replaceAll(r"/\*", "/*").replaceAll(r"*\/", "*/");

int _skipString(String text, int start, int end) {
  final quote = text[start];
  var i = start + 1;
  while (i < end) {
    final c = text[i];
    i++;
    if (c == r"\" && i < end) {
      i++;
      continue;
    }
    if (c == quote) break;
  }
  return i;
}

int _skipComment(String text, int start, int end) {
  var i = start + 2;
  while (i + 1 < end && !(text[i] == "*" && text[i + 1] == "/")) {
    i++;
  }
  return i + 1 < end ? i + 2 : end;
}

class _SelectorPart {
  final String text;
  final int startOffset;
  final int endOffset;
  String? comment;

  _SelectorPart({
    required this.text,
    required this.startOffset,
    required this.endOffset,
    this.comment,
  });
}

class _CssParser {
  final String css;
  final List<CssDebugRule> rules = [];
  String? currentSection;

  _CssParser(this.css);

  static const _containerAtRules = {
    "@media",
    "@scope",
    "@supports",
    "@layer",
    "@container",
    "@document",
  };

  void parseBlock(int start, int end, List<String> atRules) {
    var i = start;
    String? pendingComment;

    while (i < end) {
      i = _skipWhitespace(i, end);
      if (i >= end) break;

      if (css[i] == "/" && i + 1 < end && css[i + 1] == "*") {
        final commentEnd = _skipComment(css, i, end);
        final raw = css.substring(i + 2, (commentEnd - 2).clamp(i + 2, end));
        final banner = _extractBannerTitle(raw);
        if (banner != null) {
          currentSection = banner;
          pendingComment = null;
        } else {
          final cleaned = _cleanComment(raw);
          if (cleaned != null) pendingComment = cleaned;
        }
        i = commentEnd;
        continue;
      }

      if (css[i] == "@") {
        i = _parseAtRule(i, end, atRules, pendingComment);
        pendingComment = null;
        continue;
      }

      final declarationEnd = atRules.any((header) => !header.startsWith("@"))
          ? _findDeclarationEnd(i, end)
          : null;
      if (declarationEnd != null) {
        _addNestedDeclaration(i, declarationEnd, atRules, pendingComment);
        i = declarationEnd;
      } else {
        i = _parseStyleRule(i, end, atRules, pendingComment);
      }
      pendingComment = null;
    }
  }

  /// End of the declaration at [start], or null if a nested rule starts there.
  int? _findDeclarationEnd(int start, int end) {
    var i = start;
    var parenDepth = 0;
    while (i < end) {
      final c = css[i];
      if (c == "/" && i + 1 < end && css[i + 1] == "*") {
        i = _skipComment(css, i, end);
        continue;
      }
      if (c == '"' || c == "'") {
        i = _skipString(css, i, end);
        continue;
      }
      if (c == "(") {
        parenDepth++;
      } else if (c == ")" && parenDepth > 0) {
        parenDepth--;
      } else if (parenDepth == 0 && c == "{") {
        return null;
      } else if (parenDepth == 0 && c == ";") {
        return i + 1;
      }
      i++;
    }
    return end;
  }

  /// A declaration next to nested rules applies to the enclosing selector.
  void _addNestedDeclaration(
    int start,
    int end,
    List<String> atRules,
    String? comment,
  ) {
    final body = minifyCss(css.substring(start, end));
    if (body.isEmpty || body == ";") return;
    rules.add(
      CssDebugRule(
        id: rules.length,
        selector: "&",
        declarationSummary: _summarizeDeclarations(body),
        body: body,
        section: currentSection,
        comment: comment,
        atRules: atRules,
        startOffset: start,
        endOffset: end,
      ),
    );
  }

  int _parseAtRule(
    int start,
    int end,
    List<String> atRules,
    String? pendingComment,
  ) {
    var i = start;
    var parenDepth = 0;
    while (i < end) {
      final c = css[i];
      if (c == "/" && i + 1 < end && css[i + 1] == "*") {
        i = _skipComment(css, i, end);
        continue;
      }
      if (c == '"' || c == "'") {
        i = _skipString(css, i, end);
        continue;
      }
      if (c == "(") {
        parenDepth++;
      } else if (c == ")" && parenDepth > 0) {
        parenDepth--;
      } else if (parenDepth == 0 && (c == ";" || c == "{")) {
        break;
      }
      i++;
    }

    final header = _stripCommentsAndCollapse(css.substring(start, i));
    final keyword =
        RegExp(r"^@[a-zA-Z-]+").firstMatch(header)?.group(0)?.toLowerCase() ??
        "";

    if (i >= end || css[i] == ";") {
      final ruleEnd = i < end ? i + 1 : end;
      final body = _stripCommentsAndCollapse(css.substring(start, ruleEnd));
      if (body.isNotEmpty) {
        rules.add(
          CssDebugRule(
            id: rules.length,
            selector: header,
            declarationSummary: body,
            body: body,
            section: currentSection,
            comment: pendingComment,
            atRules: atRules,
            startOffset: start,
            endOffset: ruleEnd,
            isAtRuleLeaf: true,
          ),
        );
      }
      return ruleEnd;
    }

    // Block at-rule `{ ... }`.
    final blockClose = _findMatchingBrace(i, end);
    if (_containerAtRules.contains(keyword)) {
      parseBlock(i + 1, blockClose, [...atRules, header]);
    } else {
      final fullEnd = blockClose < end ? blockClose + 1 : end;
      final body = minifyCss(css.substring(start, fullEnd));
      if (body.isNotEmpty) {
        rules.add(
          CssDebugRule(
            id: rules.length,
            selector: header,
            declarationSummary: keyword,
            body: body,
            section: currentSection,
            comment: pendingComment,
            atRules: atRules,
            startOffset: start,
            endOffset: fullEnd,
            isAtRuleLeaf: true,
          ),
        );
      }
    }
    return blockClose < end ? blockClose + 1 : end;
  }

  int _parseStyleRule(
    int start,
    int end,
    List<String> atRules,
    String? pendingComment,
  ) {
    final bracePos = _findRuleOpenBrace(start, end);
    if (bracePos < 0) return end;
    final closePos = _findMatchingBrace(bracePos, end);

    final rawSelectorSpan = css.substring(start, bracePos);
    if (cssBlockHasNestedRules(css, bracePos)) {
      parseBlock(bracePos + 1, closePos, [
        ...atRules,
        _stripCommentsAndCollapse(rawSelectorSpan),
      ]);
      return closePos < end ? closePos + 1 : end;
    }
    final rawBody = css.substring(bracePos + 1, closePos);
    final cleanBody = minifyCss(rawBody);
    final summary = _summarizeDeclarations(cleanBody);

    // Check for an inline comment right after `{` on the same line, e.g.:
    // `.foo { /* Hide foo */`
    String? braceLineComment;
    final bodyLeading = _leadingSameLineComment(rawBody);
    if (bodyLeading != null) {
      braceLineComment = bodyLeading;
    }

    final innerComment = _firstInnerComment(rawBody);
    final parts = _splitSelectors(start, bracePos, pendingComment);

    if (parts.isNotEmpty &&
        braceLineComment != null &&
        parts.last.comment == null) {
      parts.last.comment = braceLineComment;
    }
    if (parts.length == 1 &&
        parts.first.comment == null &&
        innerComment != null) {
      parts.first.comment = innerComment;
    }

    if (cleanBody.isNotEmpty && rawSelectorSpan.trim().isNotEmpty) {
      for (final part in parts) {
        if (part.text.isEmpty) continue;
        rules.add(
          CssDebugRule(
            id: rules.length,
            selector: part.text,
            declarationSummary: summary,
            body: cleanBody,
            section: currentSection,
            comment: part.comment,
            atRules: atRules,
            startOffset: part.startOffset,
            endOffset: part.endOffset,
          ),
        );
      }
    }
    return closePos < end ? closePos + 1 : end;
  }

  List<_SelectorPart> _splitSelectors(
    int start,
    int end,
    String? initialComment,
  ) {
    final parts = <_SelectorPart>[];
    var i = start;
    var parenDepth = 0;
    var bracketDepth = 0;
    final current = StringBuffer();
    var partStart = -1;
    var partEnd = -1;
    String? pending = initialComment;
    var seenNewlineSinceComma = false;

    void flush() {
      final text = _collapseSpaces(current.toString()).trim();
      if (text.isNotEmpty) {
        parts.add(
          _SelectorPart(
            text: text,
            startOffset: partStart < 0 ? start : partStart,
            endOffset: partEnd < 0 ? end : partEnd,
            comment: pending,
          ),
        );
      }
      current.clear();
      partStart = -1;
      partEnd = -1;
      pending = null;
    }

    while (i < end) {
      final c = css[i];
      if (c == "/" && i + 1 < end && css[i + 1] == "*") {
        final commentEnd = _skipComment(css, i, end);
        final raw = css.substring(i + 2, (commentEnd - 2).clamp(i + 2, end));
        final banner = _extractBannerTitle(raw);
        final cleaned = banner ?? _cleanComment(raw);
        if (cleaned != null) {
          if (current.isNotEmpty) {
            // Trailing comment after selector text before comma or `{`:
            // e.g. `.ctop /* Residual back-to-top */ {`
            pending ??= cleaned;
          } else if (parts.isNotEmpty && !seenNewlineSinceComma) {
            // Trailing same-line comment right after `,`:
            // e.g. `.share-button, /* Hide share button */`
            // More specific than any preceding group comment on that selector.
            parts.last.comment = cleaned;
          } else {
            pending = cleaned;
          }
        }
        i = commentEnd;
        continue;
      }
      if (c == '"' || c == "'") {
        final strEnd = _skipString(css, i, end);
        if (partStart < 0) partStart = i;
        current.write(css.substring(i, strEnd));
        partEnd = strEnd;
        i = strEnd;
        continue;
      }
      if (c == "(") {
        parenDepth++;
      } else if (c == ")" && parenDepth > 0) {
        parenDepth--;
      } else if (c == "[") {
        bracketDepth++;
      } else if (c == "]" && bracketDepth > 0) {
        bracketDepth--;
      } else if (c == "," && parenDepth == 0 && bracketDepth == 0) {
        flush();
        seenNewlineSinceComma = false;
        i++;
        continue;
      }

      if (c == "\n") {
        if (current.isEmpty) seenNewlineSinceComma = true;
        current.write(" ");
      } else if (c == " " || c == "\t" || c == "\r") {
        if (current.isNotEmpty) current.write(" ");
      } else {
        if (partStart < 0) partStart = i;
        current.write(c);
        partEnd = i + 1;
      }
      i++;
    }
    flush();
    return parts;
  }

  int _skipWhitespace(int i, int end) {
    while (i < end &&
        (css[i] == " " ||
            css[i] == "\t" ||
            css[i] == "\n" ||
            css[i] == "\r" ||
            css[i] == "\f")) {
      i++;
    }
    return i;
  }

  int _findRuleOpenBrace(int start, int end) {
    var i = start;
    while (i < end) {
      final c = css[i];
      if (c == "/" && i + 1 < end && css[i + 1] == "*") {
        i = _skipComment(css, i, end);
        continue;
      }
      if (c == '"' || c == "'") {
        i = _skipString(css, i, end);
        continue;
      }
      if (c == "{") return i;
      i++;
    }
    return -1;
  }

  int _findMatchingBrace(int openPos, int end) {
    var depth = 0;
    var i = openPos;
    while (i < end) {
      final c = css[i];
      if (c == "/" && i + 1 < end && css[i + 1] == "*") {
        i = _skipComment(css, i, end);
        continue;
      }
      if (c == '"' || c == "'") {
        i = _skipString(css, i, end);
        continue;
      }
      if (c == "{") {
        depth++;
      } else if (c == "}") {
        depth--;
        if (depth == 0) return i;
      }
      i++;
    }
    return end;
  }
}

String _collapseSpaces(String text) =>
    text.replaceAll(RegExp(r"\s+"), " ").trim();

String _stripCommentsAndCollapse(String text) => minifyCss(text);

String? _extractBannerTitle(String raw) {
  if (!raw.contains("===") && !raw.contains("---")) return null;
  for (final line in raw.split("\n")) {
    final cleaned = line
        .trim()
        .replaceFirst(RegExp(r"^[*\-=\s]+"), "")
        .replaceFirst(RegExp(r"[*\-=\s]+$"), "")
        .trim();
    if (cleaned.isNotEmpty) return cleaned;
  }
  return null;
}

String? _cleanComment(String raw) {
  final lines = <String>[];
  for (final line in raw.split("\n")) {
    final cleaned = line.trim().replaceFirst(RegExp(r"^\*+\s?"), "").trim();
    if (cleaned.isEmpty) continue;
    if (RegExp(r"^[=\-]+$").hasMatch(cleaned)) continue;
    lines.add(cleaned);
  }
  if (lines.isEmpty) return null;
  return lines.join(" ");
}

String? _leadingSameLineComment(String rawBody) {
  var i = 0;
  while (i < rawBody.length && (rawBody[i] == " " || rawBody[i] == "\t")) {
    i++;
  }
  if (i + 1 < rawBody.length && rawBody[i] == "/" && rawBody[i + 1] == "*") {
    final end = _skipComment(rawBody, i, rawBody.length);
    return _cleanComment(
      rawBody.substring(i + 2, (end - 2).clamp(i + 2, rawBody.length)),
    );
  }
  return null;
}

String? _firstInnerComment(String rawBody) {
  var i = 0;
  while (i < rawBody.length) {
    final c = rawBody[i];
    if (c == '"' || c == "'") {
      i = _skipString(rawBody, i, rawBody.length);
      continue;
    }
    if (c == "/" && i + 1 < rawBody.length && rawBody[i + 1] == "*") {
      final end = _skipComment(rawBody, i, rawBody.length);
      final cleaned = _cleanComment(
        rawBody.substring(i + 2, (end - 2).clamp(i + 2, rawBody.length)),
      );
      if (cleaned != null) return cleaned;
      i = end;
      continue;
    }
    i++;
  }
  return null;
}

String _summarizeDeclarations(String cleanBody) {
  final decls = cleanBody
      .split(";")
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .map((s) => s.replaceAll(RegExp(r"\s*!important\s*$"), ""))
      .toList();
  if (decls.isEmpty) return "";
  if (decls.length == 1) return decls.first;
  return "${decls.first} (+${decls.length - 1})";
}
