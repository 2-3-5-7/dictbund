import "dart:async";
import "dart:io";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/css_code_controller.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/css_preview.dart";
import "package:dictbund/web/css_tools.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/foundation.dart" show kIsWeb;
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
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

enum _WorkbenchTab { rules, code }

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
  late final _css = CssCodeEditingController(text: widget.dictionary.web!.css);
  late final _word = TextEditingController(text: widget.word);
  late String _query = widget.word;
  late bool _adBlock = widget.dictionary.web!.adBlock;
  late final _preview = CssPreview(_css.text);
  final _focus = FocusNode();
  _WorkbenchTab _tab = _WorkbenchTab.rules;

  // Preview loads the page with a temporary ad-blocking toggle and no static
  // CSS (live CSS is managed exclusively by _preview). Chat auto-fill/send is
  // always disabled during preview.
  DictionaryEntry get _sample => widget.dictionary.copyWith(
    web: widget.dictionary.web!.copyWith(
      css: "",
      adBlock: _adBlock,
      chat: () => null,
    ),
  );

  @override
  void initState() {
    super.initState();
    if (_preview.rules.isEmpty) _tab = _WorkbenchTab.code;
  }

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
    if (value.isNotEmpty && _query != value) setState(() => _query = value);
  }

  void _toggleComment() {
    final next = toggleCssLineComments(_css.text, _css.selection);
    _css.value = next;
    _preview.edit(next.text);
    _focus.requestFocus();
  }

  void _jumpToRule(CssDebugRule rule) {
    final start = rule.startOffset.clamp(0, _css.text.length);
    final end = rule.endOffset.clamp(start, _css.text.length);
    setState(() => _tab = _WorkbenchTab.code);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _css.selection = TextSelection(baseOffset: start, extentOffset: end);
      _focus.requestFocus();
    });
  }

  String _compactAtRule(String atRule) {
    if (!atRule.startsWith("@")) return "&";
    final lower = atRule.toLowerCase();
    if (lower.startsWith("@scope")) return "@scope";
    if (lower.startsWith("@media")) {
      final cond = RegExp(r"\([^)]+\)").firstMatch(atRule)?.group(0);
      return cond == null ? "@media" : "@media $cond";
    }
    final first = atRule.split(RegExp(r"\s+")).first;
    return first;
  }

  Widget _matchBadge(BuildContext context, int? count) {
    final palette = Palette.of(context);
    final bool hasCount = count != null && count >= 0;
    final bool zero = hasCount && count == 0;
    final label = hasCount ? "×$count" : "—";
    final Color bg;
    final Color fg;
    if (!hasCount) {
      bg = palette.line.withValues(alpha: 0.45);
      fg = palette.inkSoft;
    } else if (zero) {
      bg = Colors.amber.withValues(alpha: 0.18);
      fg = const Color(0xFF8A5A00);
    } else {
      bg = palette.raised;
      fg = palette.ink;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: "Consolas",
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _rulesView(BuildContext context, Strings s) {
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final rules = _preview.rules;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              key: const ValueKey("cssEnableAll"),
              onPressed: rules.isEmpty || _preview.allRulesEnabled
                  ? null
                  : _preview.enableAllRules,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
              child: Text(s.cssEnableAll),
            ),
            TextButton(
              key: const ValueKey("cssDisableAll"),
              onPressed: rules.isEmpty || _preview.allRulesDisabled
                  ? null
                  : _preview.disableAllRules,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
              child: Text(s.cssDisableAll),
            ),
            TextButton(
              key: const ValueKey("cssInvert"),
              onPressed: rules.isEmpty ? null : _preview.invertRules,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
              child: Text(s.cssInvert),
            ),
            IconButton(
              key: const ValueKey("cssRefreshCounts"),
              tooltip: s.cssRefreshCounts,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              onPressed: _preview.ready && !_preview.counting
                  ? () => unawaited(_preview.refreshCounts())
                  : null,
              icon: _preview.counting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: rules.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      s.cssEmptyRules,
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey("cssRuleList"),
                  padding: const EdgeInsets.only(top: 6, bottom: 16),
                  itemCount: rules.length,
                  itemBuilder: (context, index) {
                    final rule = rules[index];
                    final prevSection = index > 0
                        ? rules[index - 1].section
                        : null;
                    final showSection =
                        rule.section != null &&
                        (index == 0 || rule.section != prevSection);
                    final ruleOn = _preview.isRuleEnabled(rule.id);
                    final count = _preview.matchCounts[rule.id];
                    final sectionRules = showSection
                        ? rules.where((r) => r.section == rule.section).toList()
                        : const <CssDebugRule>[];
                    final sectionAnyOn = sectionRules.any(
                      (r) => _preview.isRuleEnabled(r.id),
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showSection)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              4,
                              index == 0 ? 4 : 12,
                              0,
                              4,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    rule.section!,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: palette.inkSoft,
                                          fontWeight: FontWeight.w600,
                                        ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => _preview.setSectionEnabled(
                                    rule.section,
                                    !sectionAnyOn,
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    minimumSize: const Size(0, 26),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    sectionAnyOn
                                        ? s.cssDisableAll
                                        : s.cssEnableAll,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _preview.toggleRule(rule.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 5,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 28,
                                  height: 24,
                                  child: Checkbox(
                                    value: ruleOn,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (_) =>
                                        _preview.toggleRule(rule.id),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Opacity(
                                    opacity: ruleOn ? 1.0 : 0.48,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            if (rule.atRules.isNotEmpty) ...[
                                              Container(
                                                margin: const EdgeInsets.only(
                                                  right: 5,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 1,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: palette.line
                                                      .withValues(alpha: 0.6),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  _compactAtRule(
                                                    rule.atRules.last,
                                                  ),
                                                  style: TextStyle(
                                                    fontFamily: "Consolas",
                                                    fontSize: 10,
                                                    color: palette.inkSoft,
                                                  ),
                                                ),
                                              ),
                                            ],
                                            Expanded(
                                              child: Tooltip(
                                                message: rule.selector,
                                                child: Text(
                                                  rule.selector,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily: "Consolas",
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (rule.comment != null)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 2,
                                            ),
                                            child: Text(
                                              rule.comment!,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(fontSize: 12),
                                            ),
                                          ),
                                        if (rule.declarationSummary.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 1,
                                            ),
                                            child: Text(
                                              rule.declarationSummary,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: "Consolas",
                                                fontSize: 12,
                                                color: palette.inkSoft,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    _matchBadge(context, count),
                                    SizedBox(
                                      width: 26,
                                      height: 24,
                                      child: IconButton(
                                        tooltip: s.cssJumpToCode,
                                        padding: EdgeInsets.zero,
                                        iconSize: 15,
                                        onPressed: () => _jumpToRule(rule),
                                        icon: Icon(
                                          Icons.code,
                                          color: palette.inkSoft,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _codeView(BuildContext context, Strings s) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              key: const ValueKey("cssCommentToggle"),
              onPressed: _toggleComment,
              icon: const Icon(Icons.comment_outlined, size: 16),
              label: Text(s.cssToggleComment),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
            ),
          ],
        ),
        if (_preview.disabledRuleCount > 0)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.cssMutedBanner(_preview.disabledRuleCount),
                    style: TextStyle(fontSize: 12, color: palette.ink),
                  ),
                ),
                TextButton(
                  onPressed: _preview.enableAllRules,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 26),
                  ),
                  child: Text(s.cssRestoreAll),
                ),
              ],
            ),
          ),
        Expanded(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.slash, control: true):
                  _toggleComment,
              const SingleActivator(
                LogicalKeyboardKey.numpadDivide,
                control: true,
              ): _toggleComment,
            },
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
                fontFamilyFallback: [
                  "Noto Sans CJK SC",
                  "Microsoft YaHei UI",
                  "PingFang SC",
                ],
                fontSize: 14,
                height: 1.55,
              ),
              decoration: InputDecoration(
                labelText: "CSS",
                alignLabelWithHint: true,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                filled: true,
                fillColor: palette.surface,
              ),
              onChanged: _preview.edit,
            ),
          ),
        ),
      ],
    );
  }

  Widget _editor(BuildContext context, Strings s) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: ListenableBuilder(
        listenable: _preview,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<_WorkbenchTab>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: [
                      ButtonSegment(
                        value: _WorkbenchTab.rules,
                        label: Text(
                          "${s.cssRulesTab} (${_preview.enabledRuleCount}/${_preview.rules.length})",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: _WorkbenchTab.code,
                        label: Text(s.cssCodeTab, maxLines: 1),
                      ),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (v) => setState(() => _tab = v.first),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  key: const ValueKey("cssLiveToggle"),
                  onPressed: _preview.toggle,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 34),
                  ),
                  icon: Icon(
                    _preview.enabled ? Icons.visibility : Icons.visibility_off,
                    size: 17,
                  ),
                  label: Text(_preview.enabled ? s.cssLive : s.cssOriginal),
                ),
              ],
            ),
            if (_preview.failed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  s.cssError,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: _tab == _WorkbenchTab.rules
                  ? _rulesView(context, s)
                  : _codeView(context, s),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final totalWidth = MediaQuery.sizeOf(context).width;
    final editorWidth = (totalWidth * .36).clamp(340.0, 540.0);
    final toolShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final toolText = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: 12, fontWeight: FontWeight.w400);
    ButtonStyle secondaryStyle({bool active = false}) =>
        OutlinedButton.styleFrom(
          foregroundColor: active ? palette.ink : palette.inkSoft,
          backgroundColor: active ? palette.raised : palette.surface,
          side: BorderSide(color: palette.line),
          shape: toolShape,
          fixedSize: const Size.fromHeight(34),
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          textStyle: toolText,
        );
    final primaryStyle = FilledButton.styleFrom(
      shape: toolShape,
      fixedSize: const Size.fromHeight(34),
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      textStyle: toolText,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f12): () =>
            unawaited(_preview.devTools()),
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            const BackButton(),
                            const SizedBox(width: 4),
                            if (totalWidth >= 820) ...[
                              Expanded(
                                child: Text(
                                  widget.dictionary.name.isEmpty
                                      ? s.cssPreview
                                      : widget.dictionary.fullName,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            if (_sample.web!.urlTemplate.contains("<word>"))
                              Flexible(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 260,
                                  ),
                                  child: SizedBox(
                                    height: 36,
                                    child: TextField(
                                      controller: _word,
                                      onSubmitted: (_) => _search(),
                                      textAlignVertical:
                                          TextAlignVertical.center,
                                      textInputAction: TextInputAction.search,
                                      decoration: InputDecoration(
                                        hintText: s.searchHint,
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.fromLTRB(
                                              12,
                                              0,
                                              6,
                                              0,
                                            ),
                                        suffixIconConstraints:
                                            const BoxConstraints(
                                              minHeight: 34,
                                              maxHeight: 34,
                                            ),
                                        suffixIcon: IconButton(
                                          icon: const Icon(
                                            Icons.search,
                                            size: 18,
                                          ),
                                          padding: EdgeInsets.zero,
                                          onPressed: _search,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    SizedBox(
                      width: editorWidth,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Tooltip(
                                message: s.cssTempAdBlockTooltip,
                                child: Semantics(
                                  toggled: _adBlock,
                                  child: OutlinedButton(
                                    key: const ValueKey("cssAdBlockToggle"),
                                    style: secondaryStyle(active: _adBlock),
                                    onPressed: () =>
                                        setState(() => _adBlock = !_adBlock),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(s.adBlock, maxLines: 1),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Tooltip(
                                message: s.cssDevTools,
                                child: OutlinedButton(
                                  style: secondaryStyle(),
                                  onPressed: _preview.devTools,
                                  child: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.code, size: 15),
                                        SizedBox(width: 4),
                                        Text("F12", maxLines: 1),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton(
                                key: const ValueKey("cssApply"),
                                style: primaryStyle,
                                onPressed: () =>
                                    Navigator.of(context).pop(_css.text),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(s.save, maxLines: 1),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: WebDictionaryPage(
                        dictionary: _sample,
                        word: _query,
                        prompt: ProviderScope.containerOf(
                          context,
                          listen: false,
                        ).read(libraryProvider).questionOf(_sample, _query),
                        preview: _preview,
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    SizedBox(width: editorWidth, child: _editor(context, s)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
