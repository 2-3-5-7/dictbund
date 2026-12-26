import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";
import "package:flutter_inappwebview/flutter_inappwebview.dart";

/// Script that adds [css] as a style sheet, adding it again if the page
/// replaces the document head.
String webDictionaryStyleScript(String css, {required String id}) {
  final encoded = jsonEncode(css);
  final encodedId = jsonEncode(id);
  return """
(function() {
  var css = $encoded;
  var id = $encodedId;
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
    if (style.parentNode !== head) head.appendChild(style);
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

typedef CssMatch = ({String css, int count});

/// Draft CSS lives only in this page. Navigation always replays the latest
/// draft, and edits only replace the style element, preserving scroll state.
class CssPreview extends ChangeNotifier {
  CssPreview(this._draft);
  String _draft;
  Timer? _timer;
  InAppWebViewController? _controller;
  bool _disposed = false;
  bool ready = false;
  bool picking = false;
  bool enabled = true;
  bool failed = false;
  List<CssMatch> matches = const [];

  void attach(InAppWebViewController controller) {
    if (_disposed) return;
    _controller = controller;
    controller.addJavaScriptHandler(
      handlerName: "DictBundPicker",
      callback: _picked,
    );
  }

  void _picked(List<dynamic> args) {
    if (_disposed || !picking || args.isEmpty || args.first is! List) return;
    final rows = args.first as List;
    matches = [
      for (final row in rows.take(6))
        if (row case {"css": final String css, "count": final int count}
            when css.isNotEmpty &&
                css.length <= 512 &&
                count > 0 &&
                !RegExp(r"[{};\r\n]").hasMatch(css))
          (css: css, count: count),
    ];
    picking = false;
    notifyListeners();
  }

  void loading() {
    if (_disposed) return;
    ready = false;
    picking = false;
    matches = const [];
    _timer?.cancel();
    notifyListeners();
  }

  Future<void> loaded() async {
    if (_disposed) return;
    ready = true;
    notifyListeners();
    await _apply();
  }

  void edit(String value) {
    _draft = value;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 160), _apply);
  }

  void toggle() {
    enabled = !enabled;
    notifyListeners();
    unawaited(_apply());
  }

  Future<void> _apply() => _evaluate(
    webDictionaryStyleScript(enabled ? _draft : "", id: "dictbund-css"),
  );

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
      picking = false;
      notifyListeners();
    }
  }

  Future<void> pick() async {
    if (!ready) return;
    picking = !picking;
    matches = const [];
    notifyListeners();
    await _evaluate(picking ? startCssPicker : stopCssPicker);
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

/// One shot, main document only. The page can suggest a selector but never
/// writes to the editor, the clipboard or the user's saved dictionary.
const stopCssPicker = "window.__dictbundStopPicker?.();";
const startCssPicker = r"""
(() => {
  window.__dictbundStopPicker?.();
  const outline = document.createElement('div');
  outline.style.cssText = 'all:initial!important;position:fixed!important;pointer-events:none!important;z-index:2147483647!important;background:rgba(219,108,47,.14)!important;outline:2px solid #de652c!important;box-sizing:border-box!important;';
  document.documentElement.appendChild(outline);
  function hover(e) {
    const r = e.target.getBoundingClientRect();
    for (const prop of ['left','top','width','height'])
      outline.style.setProperty(prop, r[prop]+'px', 'important');
  }
  function stop(){
    outline.remove();
    window.removeEventListener('pointermove',hover,true);
    window.removeEventListener('click',select,true);
    window.removeEventListener('keydown',key,true);
    delete window.__dictbundStopPicker;
  }
  function key(e){
    if(e.key==='Escape'){
      stop();
      window.flutter_inappwebview.callHandler('DictBundPicker',[]);
    }
  }
  function describe(el){
    const tag = CSS.escape(el.localName);
    const cls = Array.from(el.classList).filter(c=>c.length<80).slice(0,3);
    const css = el.id ? '#'+CSS.escape(el.id) : tag+cls.map(c=>'.'+CSS.escape(c)).join('');
    const count = document.querySelectorAll(css).length;
    return {css,count};
  }
  function select(e) {
    e.preventDefault();
    e.stopImmediatePropagation();
    stop();
    const rows=[];
    for(let el=e.target;el && el!==document.documentElement && rows.length<6;el=el.parentElement){
      rows.push(describe(el));
    }
    window.flutter_inappwebview.callHandler('DictBundPicker',rows);
  }
  window.__dictbundStopPicker=stop;
  window.addEventListener('pointermove',hover,true);
  window.addEventListener('click',select,true);
  window.addEventListener('keydown',key,true);
  return true;
})();
""";
