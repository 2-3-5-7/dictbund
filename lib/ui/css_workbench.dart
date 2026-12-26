import "dart:async";
import "dart:io";

import "package:dictbund/data/library.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/web/css_preview.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/foundation.dart" show kIsWeb;
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

bool get canPreviewCss => !kIsWeb && Platform.isWindows;

Future<String?> openCssWorkbench(
  BuildContext context,
  DictionaryEntry dictionary, {
  String word = "Haus",
  bool fromForm = false,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    builder: (_) =>
        CssWorkbench(dictionary: dictionary, word: word, fromForm: fromForm),
  ),
);

class CssWorkbench extends StatefulWidget {
  final DictionaryEntry dictionary;
  final String word;
  final bool fromForm;
  const CssWorkbench({
    super.key,
    required this.dictionary,
    required this.word,
    required this.fromForm,
  });
  @override
  State<CssWorkbench> createState() => _CssWorkbenchState();
}

class _CssWorkbenchState extends State<CssWorkbench> {
  late final _css = TextEditingController(text: widget.dictionary.web!.css);
  late final _word = TextEditingController(text: widget.word);
  late String query = widget.word;
  late final _preview = CssPreview(_css.text);
  final _focus = FocusNode();
  // Preview loads the page with the dictionary's ad policy. It must never
  // fill a chat input or submit a prompt, even with auto-send turned on.
  late final _sample = widget.dictionary.copyWith(
    web: widget.dictionary.web!.copyWith(css: "", chat: () => null),
  );

  @override
  void dispose() {
    _preview.dispose();
    _css.dispose();
    _word.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _search() {
    final value = _word.text.trim();
    if (value.isNotEmpty && query != value) setState(() => query = value);
  }

  void _append(String selector, {bool hide = false}) {
    final before = _css.text.trimRight();
    final rule = hide
        ? "$selector { display: none !important; }"
        : "$selector {\n  \n}";
    final value = before.isEmpty ? rule : "$before\n\n$rule";
    _css.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length - (hide ? 0 : 2)),
    );
    _preview.edit(value);
    if (!_preview.enabled) _preview.toggle();
    _focus.requestFocus();
  }

  Future<void> _copy(Strings s) async {
    final selectors = _preview.matches
        .map((m) => "${m.css} (×${m.count})")
        .join("\n");
    await Clipboard.setData(
      ClipboardData(text: "${s.cssAiPrompt}\n\n$selectors\n\n${_css.text}"),
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.cssCopied)));
    }
  }

  Widget _editor(Strings s) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(
            listenable: _preview,
            builder: (context, child) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _preview.ready ? _preview.pick : null,
                      icon: Icon(
                        _preview.picking ? Icons.close : Icons.ads_click,
                        size: 18,
                      ),
                      label: Text(_preview.picking ? s.cancel : s.cssPick),
                    ),
                    TextButton.icon(
                      onPressed: _preview.toggle,
                      icon: Icon(
                        _preview.enabled
                            ? Icons.visibility
                            : Icons.visibility_off,
                        size: 18,
                      ),
                      label: Text(_preview.enabled ? s.cssLive : s.cssOriginal),
                    ),
                    IconButton(
                      tooltip: s.cssCopy,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      onPressed: () => _copy(s),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_preview.failed)
                  Text(
                    s.cssError,
                    style: TextStyle(color: theme.colorScheme.error),
                  )
                else if (_preview.matches.isEmpty)
                  Text(
                    _preview.picking ? s.cssPicking : s.cssTip,
                    style: theme.textTheme.bodySmall,
                  )
                else ...[
                  Text(s.cssElements, style: theme.textTheme.labelMedium),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .22,
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in _preview.matches)
                          Row(
                            children: [
                              Expanded(
                                child: Tooltip(
                                  message: m.css,
                                  child: Text(
                                    m.css,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontFamily: "Consolas",
                                    ),
                                  ),
                                ),
                              ),
                              Text("×${m.count}"),
                              IconButton(
                                tooltip: s.cssInsert,
                                onPressed: () => _append(m.css),
                                icon: const Icon(Icons.add, size: 19),
                              ),
                              IconButton(
                                tooltip: s.cssHide,
                                onPressed: () => _append(m.css, hide: true),
                                icon: const Icon(
                                  Icons.visibility_off_outlined,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
              ],
            ),
          ),
          Expanded(
            child: TextField(
              key: const ValueKey("cssDraft"),
              controller: _css,
              focusNode: _focus,
              autocorrect: false,
              enableSuggestions: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              keyboardType: TextInputType.multiline,
              maxLines: null,
              minLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(
                fontFamily: "Consolas",
                fontSize: 14,
                height: 1.5,
              ),
              decoration: const InputDecoration(
                labelText: "CSS",
                alignLabelWithHint: true,
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
              onChanged: _preview.edit,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f12): () =>
            unawaited(_preview.devTools()),
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 4,
          title: Row(
            children: [
              if (MediaQuery.sizeOf(context).width >= 780)
                Expanded(
                  child: Text(
                    widget.dictionary.name.isEmpty
                        ? s.cssPreview
                        : widget.dictionary.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (_sample.web!.urlTemplate.contains("<word>"))
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: TextField(
                      controller: _word,
                      onSubmitted: (_) => _search(),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: s.searchHint,
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.search),
                          onPressed: _search,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: _preview.devTools,
              icon: const Icon(Icons.developer_mode, size: 18),
              label: Text(
                MediaQuery.sizeOf(context).width > 680 ? s.cssDevTools : "F12",
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FilledButton(
                key: const ValueKey("cssApply"),
                onPressed: () => Navigator.of(context).pop(_css.text),
                child: Text(widget.fromForm ? s.cssApply : s.save),
              ),
            ),
          ],
        ),
        body: Row(
          children: [
            Expanded(
              child: WebDictionaryPage(
                dictionary: _sample,
                word: query,
                preview: _preview,
              ),
            ),
            const VerticalDivider(width: 1),
            SizedBox(
              width: (MediaQuery.sizeOf(context).width * .34).clamp(
                300.0,
                510.0,
              ),
              child: _editor(s),
            ),
          ],
        ),
      ),
    );
  }
}
