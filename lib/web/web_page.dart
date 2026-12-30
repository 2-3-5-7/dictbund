// One web dictionary's page for a word: the site itself, with its own CSS
// added and ads blocked. An AI chat page is opened fresh for each lookup,
// the question is typed into its input box, and sent automatically once.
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
import "package:dictbund/web/css_preview.dart";
import "package:dictbund/web/css_tools.dart";
import "package:dictbund/web/escape_key.dart";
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

/// Zero-specificity stylesheet for ad slots so any dictionary CSS rule
/// (including overrides with `!important`) always wins the cascade.
String webDictionaryAdBlockCss() =>
    ":where(${webDictionaryAdSelectors.join(",")}) { display: none !important; }";

List<ContentBlocker> _adContentBlockers() => [
  for (final host in webDictionaryAdHosts)
    ContentBlocker(
      trigger: ContentBlockerTrigger(
        urlFilter: "^https?://([^/]+\\.)?${RegExp.escape(host)}[:/]",
      ),
      action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
    ),
];

/// The empty answer that stands in for a blocked ad request on Windows,
/// where WebView2 has no content blockers.
WebResourceResponse blockedResponse() => WebResourceResponse(
  contentType: "text/plain",
  data: Uint8List(0),
  statusCode: 204,
  reasonPhrase: "No Content",
);

const defaultWindowsRemoteDebugPort = 9222;

int? _windowsRemoteDebugPort;

/// Active Windows WebView2 CDP remote debugging port, or `null` when off.
int? get windowsRemoteDebugPort => _windowsRemoteDebugPort;

/// Configures the Windows WebView2 CDP remote debugging port before the first
/// WebView is created. Listens on localhost only (`127.0.0.1`).
void configureWindowsRemoteDebugPort(int? port) {
  _windowsRemoteDebugPort = (port != null && port > 0 && port <= 65535)
      ? port
      : null;
}

/// Enables or disables Android WebView remote debugging (`chrome://inspect` /
/// `adb forward` CDP). Takes effect immediately at runtime without restart.
Future<void> configureAndroidRemoteDebug(bool enabled) async {
  if (kIsWeb || !Platform.isAndroid) return;
  try {
    await InAppWebViewController.setWebContentsDebuggingEnabled(enabled);
  } catch (_) {}
}

Future<WebViewEnvironment>? _windowsEnvironment;

/// The one WebView2 environment of the app, so every web dictionary
/// shares cookies and sign-ins in one profile folder.
Future<WebViewEnvironment> sharedWindowsEnvironment() =>
    _windowsEnvironment ??= getApplicationSupportDirectory().then((dir) {
      final port = _windowsRemoteDebugPort;
      return WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: p.join(dir.path, "webview2"),
          additionalBrowserArguments: port == null
              ? null
              : "--remote-debugging-port=$port --remote-allow-origins=*",
        ),
      );
    });

/// Whether this platform can show web pages inside the app.
bool get canShowWebPages =>
    !kIsWeb && (Platform.isAndroid || Platform.isWindows || Platform.isIOS);

/// What an AI chat page is doing with the current lookup.
enum ChatStatus { filling, filled, noInput, fillFailed, sending, sent }

/// Loading status reported by a [WebDictionaryPage].
enum WebLoadState { loading, ready, error }

class WebDictionaryPage extends StatefulWidget {
  final String word;
  final DictionaryEntry dictionary;

  /// What a chat page is asked, with [word] already in it.
  final String prompt;

  /// Only the user-opened Windows CSS workbench supplies this controller.
  final CssPreview? preview;

  /// Optional callback notified as the page starts, finishes, or fails to load.
  final ValueChanged<WebLoadState>? onLoadStateChanged;

  /// Called when Esc is pressed inside the page.
  final VoidCallback? onEscape;

  const WebDictionaryPage({
    super.key,
    required this.word,
    required this.dictionary,
    required this.prompt,
    this.preview,
    this.onLoadStateChanged,
    this.onEscape,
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
      if (widget.word != old.word ||
          widget.prompt != old.prompt ||
          _config.chat != old.dictionary.web?.chat) {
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
        text: widget.prompt,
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
    if (status == ChatStatus.filled) {
      unawaited(_send());
    }
  }

  UnmodifiableListView<UserScript> _userScripts() {
    final compactCss = widget.preview != null
        ? widget.preview!.activeCss
        : minifyCss(_config.css);
    return UnmodifiableListView([
      escapeKeyScript(),
      if (_config.adBlock)
        UserScript(
          source: webDictionaryStyleScript(
            webDictionaryAdBlockCss(),
            id: "dictbund-adblock",
            beforeId: "dictbund-css",
          ),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      if (compactCss.isNotEmpty)
        UserScript(
          source: webDictionaryStyleScript(compactCss, id: "dictbund-css"),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
    ]);
  }

  Widget _webView(WebViewEnvironment? environment) {
    final url = _config.urlFor(widget.word);
    _loadedUrl ??= url;
    // Android and iOS block ad requests with content blockers. WebView2 on
    // Windows has none, so there each request is checked before it goes.
    final interceptAds = _config.adBlock && _isWindows;
    return InAppWebView(
      key: ValueKey((widget.dictionary.id, _config.css, _config.adBlock)),
      webViewEnvironment: environment,
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialUserScripts: _userScripts(),
      initialSettings: InAppWebViewSettings(
        isInspectable: _isWindows && widget.preview != null,
        algorithmicDarkeningAllowed: false,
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
        widget.preview?.attach(controller);
        listenForEscape(controller, () => widget.onEscape);
        if (_config.isChat) {
          controller.addJavaScriptHandler(
            handlerName: "WebDictionaryChat",
            callback: _onChatReport,
          );
        }
      },
      onLoadStart: (controller, url) {
        widget.preview?.loading();
        widget.onLoadStateChanged?.call(WebLoadState.loading);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame == true) {
          widget.onLoadStateChanged?.call(WebLoadState.error);
        }
      },
      onLoadStop: (controller, url) async {
        widget.onLoadStateChanged?.call(WebLoadState.ready);
        if (widget.preview case final preview?) {
          await preview.loaded();
          return;
        }
        final compactCss = minifyCss(_config.css);
        if (compactCss.isNotEmpty) {
          await controller.evaluateJavascript(
            source: webDictionaryStyleScript(compactCss, id: "dictbund-css"),
          );
        }
        if (mounted && _config.isChat) {
          if (_fillStartedFor == _chatToken &&
              _chatStatus != ChatStatus.sent &&
              _chatStatus != ChatStatus.noInput) {
            // If the chat site itself reloaded mid-load (wiping our injected
            // helper before submission completed), restart fill/send cleanly.
            final alive = await controller.evaluateJavascript(
              source: "Boolean(window.__dictbundChat)",
            );
            if (alive != true && alive != "true") {
              _fillStartedFor = -1;
              _sendStartedFor = -1;
            }
          }
          if (mounted) await _fill(controller);
        }
      },
    );
  }

  Widget _chatBanner(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final text = _chatStatus == ChatStatus.noInput
        ? s.chatNoInput
        : s.chatFillFailed;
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
    final showBanner =
        _config.isChat &&
        (_chatStatus == ChatStatus.noInput ||
            _chatStatus == ChatStatus.fillFailed);
    return BannerAbove(
      banner: showBanner ? _chatBanner(context) : null,
      child: page,
    );
  }
}

/// Shows [banner] above [child] and keeps the state of [child] when the banner
/// comes or goes. A web page that is built anew loads again, which would clear
/// a sign-in form while it is being filled in.
class BannerAbove extends StatelessWidget {
  final Widget? banner;
  final Widget child;

  const BannerAbove({super.key, required this.banner, required this.child});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (banner case final banner?) ...[banner, const Divider()],
      Expanded(key: const ValueKey("belowBanner"), child: child),
    ],
  );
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
