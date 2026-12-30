// The Esc key inside an embedded page. A page that has the keyboard focus
// keeps every key to itself, so it has to pass Esc on to the app.

import "dart:ui";

import "package:flutter_inappwebview/flutter_inappwebview.dart";

const _handlerName = "DictBundEscape";

/// Takes Esc before the page sees it, so that the key always does the same.
/// Only an input method and a full-screen page keep it.
UserScript escapeKeyScript() => UserScript(
  source:
      """
(function() {
  window.addEventListener('keydown', function(event) {
    if (event.key !== 'Escape' || event.repeat || event.isComposing) return;
    if (event.ctrlKey || event.altKey || event.shiftKey || event.metaKey) return;
    if (document.fullscreenElement) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    window.flutter_inappwebview?.callHandler('$_handlerName');
  }, true);
})();
""",
  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
);

void listenForEscape(
  InAppWebViewController controller,
  VoidCallback? Function() onEscape,
) => controller.addJavaScriptHandler(
  handlerName: _handlerName,
  callback: (_) => onEscape()?.call(),
);
