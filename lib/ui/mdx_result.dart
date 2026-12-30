import "dart:async";
import "dart:collection";
import "dart:io";

import "package:dictbund/mdx/mdx_book.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/web/escape_key.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter_inappwebview/flutter_inappwebview.dart";
import "package:html/parser.dart" as html;
import "package:material_ui/material_ui.dart";

class MdxResult extends StatefulWidget {
  final String word;
  final MdxFiles files;
  final ValueChanged<String> onLookup;

  /// Called when Esc is pressed inside the page.
  final VoidCallback? onEscape;
  const MdxResult({
    super.key,
    required this.word,
    required this.files,
    required this.onLookup,
    this.onEscape,
  });
  @override
  State<MdxResult> createState() => _MdxResultState();
}

class _MdxResultState extends State<MdxResult> {
  late final book = MdxBook(widget.files);
  late Future<String?> article = book.lookup(widget.word);
  @override
  void didUpdateWidget(MdxResult old) {
    super.didUpdateWidget(old);
    if (old.word != widget.word) article = book.lookup(widget.word);
  }

  @override
  void dispose() {
    unawaited(book.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return FutureBuilder<String?>(
      future: article,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return Center(child: Text(s.mdxInvalid));
        final data = snapshot.data;
        if (data == null) return Center(child: Text(s.mdxMissing));
        if (!canShowWebPages) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(html.parse(data).body!.text),
          );
        }
        Widget view(WebViewEnvironment? env) => InAppWebView(
          key: ObjectKey(article),
          webViewEnvironment: env,
          initialData: InAppWebViewInitialData(data: data),
          initialUserScripts: UnmodifiableListView([escapeKeyScript()]),
          onWebViewCreated: (controller) =>
              listenForEscape(controller, () => widget.onEscape),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            allowFileAccess: false,
            allowContentAccess: false,
            allowFileAccessFromFileURLs: false,
            allowUniversalAccessFromFileURLs: false,
            supportMultipleWindows: false,
            useShouldOverrideUrlLoading: true,
            mediaPlaybackRequiresUserGesture: true,
          ),
          shouldOverrideUrlLoading: (_, action) async {
            final url = action.request.url?.rawValue ?? "";
            if (url.startsWith("entry://") && mounted) {
              widget.onLookup(decodeLink(url.substring(8).split("#").first));
            }
            return url == "about:blank" || url.startsWith("data:text/html")
                ? NavigationActionPolicy.ALLOW
                : NavigationActionPolicy.CANCEL;
          },
        );
        if (!Platform.isWindows) return view(null);
        return FutureBuilder<WebViewEnvironment>(
          future: sharedWindowsEnvironment(),
          builder: (_, env) {
            if (env.hasError) {
              return SingleChildScrollView(
                child: SelectableText(html.parse(data).body!.text),
              );
            }
            return env.hasData
                ? view(env.data)
                : const Center(child: CircularProgressIndicator());
          },
        );
      },
    );
  }
}
