// One web dictionary's page for a word: the site itself, with its own CSS
// added and ads blocked. An AI chat page is opened fresh for each lookup,
// the question is typed into its input box, and it is sent once, either
// by itself or when Send is pressed.
//
// Only one page load per lookup the user starts, in the user's own web
// view and profile.

import "dart:async";
import "dart:collection";
import "dart:convert";
import "dart:io";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/web/ad_hosts.dart";
import "package:dictbund/web/chat_script.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_inappwebview/flutter_inappwebview.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";

/// Elements hidden on every page while ad blocking is on. Only selectors
/// that name ads explicitly, so ordinary page parts are never caught.
const webDictionaryAdSelectors = [
  "ins.adsbygoogle",
  "[id^='google_ads_']",
  "[id^='div-gpt-ad']",
  "[id^='gpt-ad']",
  "[data-google-query-id]",
  "[data-ad-slot]",
  "[data-ad-unit]",
  "[data-adunit]",
  "[aria-label='Advertisement']",
  "[aria-label='advertisement']",
  ".adsbygoogle",
  ".advertisement",
  ".ad-slot",
  ".ad-container",
  ".ad-banner",
  ".ad-wrapper",
  ".adslot",
  ".adunit",
  ".OUTBRAIN",
  "[id^='taboola-']",
  "iframe[src*='doubleclick.net']",
  "iframe[src*='googlesyndication.com']",
  "iframe[src*='amazon-adsystem.com']",
];

List<ContentBlocker> _adContentBlockers() => [
  for (final host in webDictionaryAdHosts)
    ContentBlocker(
      trigger: ContentBlockerTrigger(
        urlFilter: "^https?://([^/]+\\.)?${RegExp.escape(host)}[:/]",
      ),
      action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
    ),
];

/// Script that adds [css] as a style sheet, adding it again if the page
/// replaces the document head.
String webDictionaryStyleScript(String css, {required String id}) {
  final encoded = jsonEncode(css);
  final encodedId = jsonEncode(id);
  return """
(function() {
  var css = $encoded;
  var id = $encodedId;
  function add() {
    if (document.getElementById(id)) return;
    var style = document.createElement('style');
    style.id = id;
    style.textContent = css;
    (document.head || document.documentElement).appendChild(style);
  }
  add();
  document.addEventListener('DOMContentLoaded', add);
  new MutationObserver(add).observe(document.documentElement, {childList: true});
})();
""";
}

/// Script that removes ad elements the style sheet cannot hide well
/// (iframes that keep their space, nodes added later).
String webDictionaryAdRemovalScript() {
  final selector = jsonEncode(webDictionaryAdSelectors.join(","));
  return """
(function() {
  var selector = $selector;
  function clean() {
    var nodes = document.querySelectorAll(selector);
    for (var i = 0; i < nodes.length; i++) nodes[i].remove();
  }
  var pending = false;
  function schedule() {
    if (pending) return;
    pending = true;
    setTimeout(function() { pending = false; clean(); }, 300);
  }
  clean();
  if (document.body) {
    new MutationObserver(schedule).observe(document.body, {childList: true, subtree: true});
  }
})();
""";
}

/// The empty answer that stands in for a blocked ad request on Windows,
/// where WebView2 has no content blockers.
WebResourceResponse blockedResponse() => WebResourceResponse(
  contentType: "text/plain",
  data: Uint8List(0),
  statusCode: 204,
  reasonPhrase: "No Content",
);

Future<WebViewEnvironment>? _windowsEnvironment;

/// The one WebView2 environment of the app, so every web dictionary
/// shares cookies and sign-ins in one profile folder.
Future<WebViewEnvironment> sharedWindowsEnvironment() =>
    _windowsEnvironment ??= getApplicationSupportDirectory().then(
      (dir) => WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: p.join(dir.path, "webview2"),
        ),
      ),
    );

/// Whether this platform can show web pages inside the app.
bool get canShowWebPages =>
    !kIsWeb && (Platform.isAndroid || Platform.isWindows || Platform.isIOS);

/// What an AI chat page is doing with the current lookup.
enum ChatStatus { filling, filled, noInput, fillFailed, sending, sent }

class WebDictionaryPage extends StatefulWidget {
  final String word;
  final DictionaryEntry dictionary;
  final bool dark;
  final String studyLanguage;

  const WebDictionaryPage({
    super.key,
    required this.word,
    required this.dictionary,
    required this.dark,
    required this.studyLanguage,
  });

  @override
  State<WebDictionaryPage> createState() => _WebDictionaryPageState();
}

class _WebDictionaryPageState extends State<WebDictionaryPage> {
  InAppWebViewController? _controller;
  String? _loadedUrl;
  Future<WebViewEnvironment>? _environment;

  /// Identifies the current chat lookup, so reports from a page opened for
  /// an earlier word are ignored.
  int _chatToken = 0;
  int? _fillStartedFor;
  int? _sendStartedFor;
  ChatStatus _chatStatus = ChatStatus.filling;

  WebDictionaryConfig get _config => widget.dictionary.web!;
  bool get _isWindows => !kIsWeb && Platform.isWindows;

  @override
  void initState() {
    super.initState();
    if (_isWindows) _environment = sharedWindowsEnvironment();
  }

  @override
  void didUpdateWidget(WebDictionaryPage old) {
    super.didUpdateWidget(old);
    final controller = _controller;
    if (controller == null) return;
    if (_config.isChat) {
      if (widget.word != old.word || _config.chat != old.dictionary.web?.chat) {
        _restartChat();
      }
      return;
    }
    final url = _config.urlFor(widget.word);
    if (url != _loadedUrl) {
      _loadedUrl = url;
      unawaited(controller.loadUrl(urlRequest: URLRequest(url: WebUri(url))));
    }
  }

  String _question(WebDictionaryChat chat) =>
      chat.promptFor(widget.word, language: widget.studyLanguage);

  /// Opens the chat page again, which starts a new conversation on most
  /// sites, and fills the question once it has loaded.
  void _restartChat() {
    final url = _config.urlFor(widget.word);
    setState(() {
      _chatToken++;
      _chatStatus = ChatStatus.filling;
      _loadedUrl = url;
    });
    unawaited(_controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url))));
  }

  Map<String, Object> _chatOptions(WebDictionaryChat chat) =>
      webDictionaryChatOptions(
        token: _chatToken,
        text: _question(chat),
        inputSelector: chat.inputSelector,
        submitSelector: chat.submitSelector,
        richEditor: chat.richEditor,
      );

  Future<void> _fill(InAppWebViewController controller) async {
    final chat = _config.chat;
    // Fill once per lookup, but again after a sign-in page led back to the
    // chat, where the first try found no input box.
    if (chat == null ||
        _fillStartedFor == _chatToken && _chatStatus != ChatStatus.noInput) {
      return;
    }
    if (_chatStatus == ChatStatus.noInput) {
      setState(() => _chatStatus = ChatStatus.filling);
    }
    _fillStartedFor = _chatToken;
    await controller.evaluateJavascript(
      source: webDictionaryChatCall("fill", _chatOptions(chat)),
    );
  }

  Future<void> _send() async {
    final chat = _config.chat;
    final controller = _controller;
    // One send per lookup.
    if (chat == null || controller == null || _sendStartedFor == _chatToken) {
      return;
    }
    _sendStartedFor = _chatToken;
    setState(() => _chatStatus = ChatStatus.sending);
    await controller.evaluateJavascript(
      source: webDictionaryChatCall("send", _chatOptions(chat)),
    );
  }

  void _onChatReport(List<dynamic> args) {
    if (args.isEmpty || args[0] is! String || !mounted) return;
    final Object? message;
    try {
      message = jsonDecode(args[0] as String);
    } on FormatException {
      return;
    }
    if (message is! Map || message["token"] != _chatToken) return;
    final status = switch (message["event"]) {
      "filled" => ChatStatus.filled,
      "noInput" => ChatStatus.noInput,
      "fillFailed" => ChatStatus.fillFailed,
      "sent" => ChatStatus.sent,
      _ => null,
    };
    if (status == null) return;
    // Once a send has started, only its own result counts.
    if (_sendStartedFor == _chatToken &&
        status != ChatStatus.sent &&
        status != ChatStatus.noInput) {
      return;
    }
    setState(() => _chatStatus = status);
    final chat = _config.chat;
    if (status == ChatStatus.filled && chat != null && chat.autoSend) {
      unawaited(_send());
    }
  }

  UnmodifiableListView<UserScript> _userScripts() => UnmodifiableListView([
    if (_config.css.trim().isNotEmpty)
      UserScript(
        source: webDictionaryStyleScript(_config.css, id: "dictbund-css"),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      ),
    if (_config.adBlock) ...[
      UserScript(
        source: webDictionaryStyleScript(
          "${webDictionaryAdSelectors.join(",")} "
          "{display: none !important;}",
          id: "dictbund-adblock",
        ),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      ),
      UserScript(
        source: webDictionaryAdRemovalScript(),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
      ),
    ],
  ]);

  Widget _webView(WebViewEnvironment? environment) {
    final url = _config.urlFor(widget.word);
    _loadedUrl ??= url;
    // Android and iOS block ad requests with content blockers. WebView2 on
    // Windows has none, so there each request is checked before it goes.
    final interceptAds = _config.adBlock && _isWindows;
    return InAppWebView(
      key: ValueKey("web-${widget.dictionary.id}-${widget.dark}"),
      webViewEnvironment: environment,
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialUserScripts: _userScripts(),
      initialSettings: InAppWebViewSettings(
        algorithmicDarkeningAllowed: widget.dark && _config.autoDarkMode,
        supportMultipleWindows: false,
        javaScriptCanOpenWindowsAutomatically: false,
        mediaPlaybackRequiresUserGesture: true,
        useHybridComposition: true,
        contentBlockers: _config.adBlock && !_isWindows
            ? _adContentBlockers()
            : null,
        useShouldInterceptRequest: interceptAds,
      ),
      shouldInterceptRequest: interceptAds
          ? (controller, request) async =>
                isWebDictionaryAdUrl(request.url.toString())
                ? blockedResponse()
                : null
          : null,
      gestureRecognizers: {
        Factory<VerticalDragGestureRecognizer>(
          () => VerticalDragGestureRecognizer(),
        ),
        Factory<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: const Duration(milliseconds: 200),
          ),
        ),
      },
      onWebViewCreated: (controller) {
        _controller = controller;
        if (_config.isChat) {
          controller.addJavaScriptHandler(
            handlerName: "WebDictionaryChat",
            callback: _onChatReport,
          );
        }
      },
      onLoadStop: (controller, url) async {
        if (_config.isChat) await _fill(controller);
      },
    );
  }

  Widget _chatBar(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final text = switch (_chatStatus) {
      ChatStatus.filling => s.chatFilling,
      ChatStatus.filled => s.chatFilled,
      ChatStatus.noInput => s.chatNoInput,
      ChatStatus.fillFailed => s.chatFillFailed,
      ChatStatus.sending => s.chatSending,
      ChatStatus.sent => s.chatSent,
    };
    final canSend =
        _sendStartedFor != _chatToken &&
        (_chatStatus == ChatStatus.filled ||
            _chatStatus == ChatStatus.fillFailed);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 10, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              key: const ValueKey("chatStatus"),
              style: theme.textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(onPressed: _restartChat, child: Text(s.chatRestart)),
          const SizedBox(width: 6),
          FilledButton(
            key: const ValueKey("chatSend"),
            onPressed: canSend ? _send : null,
            child: Text(s.chatSend),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!canShowWebPages) return NoWebView(url: _config.urlFor(widget.word));
    final environment = _environment;
    final Widget page = environment == null
        ? _webView(null)
        : FutureBuilder<WebViewEnvironment>(
            future: environment,
            builder: (context, snapshot) {
              if (!snapshot.hasData && !snapshot.hasError) {
                return const Center(child: CircularProgressIndicator());
              }
              return _webView(snapshot.data);
            },
          );
    if (!_config.isChat) return page;
    return Column(
      children: [
        _chatBar(context),
        const Divider(),
        Expanded(child: page),
      ],
    );
  }
}

/// Stands in for a web page where this platform has no web view.
class NoWebView extends StatelessWidget {
  final String url;

  const NoWebView({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.linuxNoWebView, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                s.openInBrowserHint,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              SelectableText(url, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              IconButton(
                tooltip: MaterialLocalizations.of(context).copyButtonLabel,
                icon: const Icon(Icons.copy),
                onPressed: () =>
                    unawaited(Clipboard.setData(ClipboardData(text: url))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
