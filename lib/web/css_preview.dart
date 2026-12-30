import "dart:async";
import "dart:convert";

import "package:dictbund/web/css_tools.dart";
import "package:flutter/foundation.dart";
import "package:flutter_inappwebview/flutter_inappwebview.dart";

/// Script that adds [css] as a style sheet, adding it again if the page
/// replaces the document head. When [beforeId] is given and that style element
/// exists in `<head>`, inserts before it so higher-priority user CSS always
/// stays later in the cascade.
String webDictionaryStyleScript(
  String css, {
  required String id,
  String? beforeId,
}) {
  final encoded = jsonEncode(css);
  final encodedId = jsonEncode(id);
  final encodedBefore = beforeId == null ? "null" : jsonEncode(beforeId);
  return """
(function() {
  var css = $encoded;
  var id = $encodedId;
  var beforeId = $encodedBefore;
  // WebView2 can run this before even <html> exists.
  var previous = window[id];
  if (previous?.disconnect) previous.disconnect();
  function add() {
    if (!window.document) return;
    var head = document.head;
    if (!head) return;
    var style = document.getElementById(id) || document.createElement('style');
    style.id = id;
    if (style.textContent !== css) style.textContent = css;
    var anchor = beforeId ? document.getElementById(beforeId) : null;
    if (anchor && anchor.parentNode === head) {
      if (style.parentNode !== head || style.nextSibling !== anchor) {
        head.insertBefore(style, anchor);
      }
    } else if (style.parentNode !== head) {
      head.appendChild(style);
    }
    observer.disconnect();
    observer.observe(document, {childList:true});
    observer.observe(document.documentElement, {childList:true});
    observer.observe(head, {childList:true});
  }
  var observer = window[id] = new MutationObserver(add);
  observer.observe(document, {childList:true, subtree:true});
  add();
})();
""";
}

/// Script that counts how many elements in the live page match each selector.
/// Returns a JSON-encoded list of ints (`-1` when the selector cannot be
/// queried via `querySelectorAll`).
String cssMatchCountScript(List<CssDebugRule> rules) {
  final payload = [
    for (final rule in rules)
      {
        "leaf": rule.isAtRuleLeaf,
        "selector": resolveNestedSelector(rule),
        "scopes": [for (final at in rule.atRules) ?extractScopeRoot(at)],
      },
  ];
  final encoded = jsonEncode(payload);
  return """
(function() {
  var items = $encoded;
  var counts = items.map(function(item) {
    if (item.leaf) return -1;
    try {
      for (var i = 0; i < item.scopes.length; i++) {
        if (!document.querySelector(item.scopes[i])) return 0;
      }
      return document.querySelectorAll(item.selector).length;
    } catch (e) {
      return -1;
    }
  });
  return JSON.stringify(counts);
})();
""";
}

/// Draft CSS lives only in this page. Navigation always replays the latest
/// draft, and edits only replace the style element, preserving scroll state.
class CssPreview extends ChangeNotifier {
  CssPreview(String initialCss) : _draft = initialCss {
    _rules = parseCssRules(initialCss);
  }

  String _draft;
  List<CssDebugRule> _rules = const [];
  Set<int> _disabledRuleIds = {};
  Map<int, int> _matchCounts = const {};
  Timer? _timer;
  InAppWebViewController? _controller;
  bool _disposed = false;
  bool ready = false;
  bool enabled = true;
  bool failed = false;
  bool counting = false;

  List<CssDebugRule> get rules => _rules;
  Set<int> get disabledRuleIds => _disabledRuleIds;
  Map<int, int> get matchCounts => _matchCounts;
  int get disabledRuleCount => _disabledRuleIds.length;
  int get enabledRuleCount => _rules.length - _disabledRuleIds.length;
  bool get allRulesEnabled => _disabledRuleIds.isEmpty;
  bool get allRulesDisabled =>
      _rules.isNotEmpty && _disabledRuleIds.length == _rules.length;

  bool isRuleEnabled(int id) => !_disabledRuleIds.contains(id);

  /// The compact CSS currently applied to the preview page.
  String get activeCss {
    if (!enabled) return "";
    if (_disabledRuleIds.isEmpty) return minifyCss(_draft);
    return minifyCss(composeDebugCss(_rules, _disabledRuleIds));
  }

  void attach(InAppWebViewController controller) {
    if (_disposed) return;
    _controller = controller;
  }

  void loading() {
    if (_disposed) return;
    ready = false;
    counting = false;
    _matchCounts = const {};
    _timer?.cancel();
    notifyListeners();
  }

  Future<void> loaded() async {
    if (_disposed) return;
    ready = true;
    notifyListeners();
    await _apply();
    await refreshCounts();
  }

  void edit(String value) {
    final prevDisabledKeys = <String, int>{};
    for (final rule in _rules) {
      if (_disabledRuleIds.contains(rule.id)) {
        prevDisabledKeys[rule.stableKey] =
            (prevDisabledKeys[rule.stableKey] ?? 0) + 1;
      }
    }
    _draft = value;
    _rules = parseCssRules(value);
    final nextDisabled = <int>{};
    for (final rule in _rules) {
      final remaining = prevDisabledKeys[rule.stableKey] ?? 0;
      if (remaining > 0) {
        nextDisabled.add(rule.id);
        prevDisabledKeys[rule.stableKey] = remaining - 1;
      }
    }
    _disabledRuleIds = nextDisabled;
    _matchCounts = const {};
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 160), () {
      unawaited(_applyAndCount());
    });
  }

  Future<void> _applyAndCount() async {
    await _apply();
    await refreshCounts();
  }

  void toggle() {
    enabled = !enabled;
    notifyListeners();
    unawaited(_apply());
  }

  void toggleRule(int id) {
    final next = {..._disabledRuleIds};
    if (!next.remove(id)) {
      next.add(id);
    } else if (!enabled) {
      enabled = true;
    }
    _disabledRuleIds = next;
    notifyListeners();
    unawaited(_apply());
  }

  void setSectionEnabled(String? section, bool on) {
    final next = {..._disabledRuleIds};
    for (final rule in _rules) {
      if (rule.section != section) continue;
      if (on) {
        next.remove(rule.id);
      } else {
        next.add(rule.id);
      }
    }
    if (on && !enabled) enabled = true;
    _disabledRuleIds = next;
    notifyListeners();
    unawaited(_apply());
  }

  void enableAllRules() {
    _disabledRuleIds = {};
    enabled = true;
    notifyListeners();
    unawaited(_apply());
  }

  void disableAllRules() {
    _disabledRuleIds = {for (final r in _rules) r.id};
    notifyListeners();
    unawaited(_apply());
  }

  void invertRules() {
    _disabledRuleIds = {
      for (final r in _rules)
        if (!_disabledRuleIds.contains(r.id)) r.id,
    };
    if (_disabledRuleIds.length < _rules.length) enabled = true;
    notifyListeners();
    unawaited(_apply());
  }

  Future<void> refreshCounts() async {
    if (!ready || _disposed) return;
    if (_rules.isEmpty) {
      _matchCounts = const {};
      notifyListeners();
      return;
    }
    final snapshot = _rules;
    counting = true;
    notifyListeners();
    try {
      final raw = await _controller?.evaluateJavascript(
        source: cssMatchCountScript(snapshot),
      );
      if (_disposed || !identical(snapshot, _rules)) return;
      final parsed = switch (raw) {
        String s => jsonDecode(s),
        List l => l,
        _ => null,
      };
      if (parsed is List && parsed.length == snapshot.length) {
        _matchCounts = {
          for (var i = 0; i < snapshot.length; i++)
            if (parsed[i] is num) snapshot[i].id: (parsed[i] as num).toInt(),
        };
      }
      if (failed) failed = false;
    } catch (_) {
      // Counting is best-effort and should not block CSS editing.
    } finally {
      if (!_disposed) {
        counting = false;
        notifyListeners();
      }
    }
  }

  Future<void> _apply() =>
      _evaluate(webDictionaryStyleScript(activeCss, id: "dictbund-css"));

  Future<void> _evaluate(String script) async {
    if (!ready || _disposed) return;
    try {
      await _controller?.evaluateJavascript(source: script);
      if (!_disposed && failed) {
        failed = false;
        notifyListeners();
      }
    } catch (_) {
      if (_disposed) return;
      failed = true;
      notifyListeners();
    }
  }

  Future<void> devTools() async {
    try {
      await _controller?.openDevTools();
    } catch (_) {
      if (!_disposed) {
        failed = true;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _controller = null;
    super.dispose();
  }
}
