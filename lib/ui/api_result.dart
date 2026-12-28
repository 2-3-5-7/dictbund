import "dart:async";
import "dart:math" as math;

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_markdown_plus/flutter_markdown_plus.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

final _codeFenceOrSpanPattern = RegExp(r"(```[\s\S]*?```|`[^`\r\n]+`)");
final _boldSpanPattern = RegExp(
  r"(?<!\*)\*\*(?!\*)((?:[^*\r\n]|\*(?!\*))+?)(?<!\*)\*\*(?!\*)",
);
final _unicodePunctOrSymbol = RegExp(r"[\p{P}\p{S}]", unicode: true);
final _whitespaceChar = RegExp(r"\s");

/// Normalizes CJK punctuation adjacent to `**...**` so strict CommonMark
/// flanking rules (e.g. `**词性：**动词` or `这是**（强变化）**动词`) render
/// properly as bold instead of leaking literal `**`, while leaving code blocks
/// and inline code untouched.
String normalizeCjkMarkdown(String input) {
  if (!input.contains("**")) return input;
  final out = StringBuffer();
  var cursor = 0;
  for (final code in _codeFenceOrSpanPattern.allMatches(input)) {
    if (code.start > cursor) {
      out.write(_normalizeProseBold(input.substring(cursor, code.start)));
    }
    out.write(code.group(0));
    cursor = code.end;
  }
  if (cursor < input.length) {
    out.write(_normalizeProseBold(input.substring(cursor)));
  }
  return out.toString();
}

String _normalizeProseBold(String prose) {
  if (!prose.contains("**")) return prose;
  final out = StringBuffer();
  var cursor = 0;
  for (final m in _boldSpanPattern.allMatches(prose)) {
    out.write(prose.substring(cursor, m.start));
    cursor = m.end;
    final rawInner = m.group(1)!;
    final inner = rawInner.trim();
    if (inner.isEmpty) {
      out.write(m.group(0));
      continue;
    }
    final first = String.fromCharCode(inner.runes.first);
    final last = String.fromCharCode(inner.runes.last);
    final before = m.start > 0 ? prose.substring(m.start - 1, m.start) : "";
    final after = m.end < prose.length ? prose.substring(m.end, m.end + 1) : "";

    final needPrefixSpace =
        _unicodePunctOrSymbol.hasMatch(first) &&
        before.isNotEmpty &&
        !_whitespaceChar.hasMatch(before) &&
        !_unicodePunctOrSymbol.hasMatch(before);
    final needSuffixSpace =
        _unicodePunctOrSymbol.hasMatch(last) &&
        after.isNotEmpty &&
        !_whitespaceChar.hasMatch(after) &&
        !_unicodePunctOrSymbol.hasMatch(after);

    if (needPrefixSpace) out.write("\u200A");
    out.write("**");
    out.write(inner);
    out.write("**");
    if (needSuffixSpace) out.write("\u200A");
  }
  out.write(prose.substring(cursor));
  return out.toString();
}

class ApiResult extends ConsumerStatefulWidget {
  final WebDictionaryApi config;
  final String word;
  final String dictionaryName;
  final bool active;
  final ValueChanged<WebLoadState>? onLoadStateChanged;

  const ApiResult({
    super.key,
    required this.config,
    required this.word,
    this.dictionaryName = "",
    required this.active,
    this.onLoadStateChanged,
  });

  @override
  ConsumerState<ApiResult> createState() => _ApiResultState();
}

class _ApiResultState extends ConsumerState<ApiResult> {
  AiRequest? _request;
  ResolvedAiTarget? _resolved;
  List<AiMessage> _messages = const [];
  bool _streaming = false;
  bool _thinking = false;
  bool _fromCache = false;
  bool _showFirstPrompt = false;
  Object? _error;
  int? _editingIndex;
  int _lookupId = 0;
  WebLoadState? _reportedLoadState;

  void _reportLoadState(WebLoadState state) {
    if (_reportedLoadState == state) return;
    _reportedLoadState = state;
    final cb = widget.onLoadStateChanged;
    if (cb == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedLoadState == state) {
        cb(state);
      }
    });
  }

  final _scrollController = ScrollController();
  final _followUpController = TextEditingController();
  final _editController = TextEditingController();
  late final _followUpFocus = FocusNode(onKeyEvent: _handleFollowUpKey);

  String get _initialPrompt => widget.config.promptFor(widget.word);

  @override
  void initState() {
    super.initState();
    _followUpController.addListener(_onComposerChanged);
    _auto();
  }

  @override
  void didUpdateWidget(ApiResult old) {
    super.didUpdateWidget(old);
    if (old.config != widget.config || old.word != widget.word) {
      _request?.close();
      _request = null;
      _resolved = null;
      _messages = const [];
      _streaming = false;
      _thinking = false;
      _fromCache = false;
      _showFirstPrompt = false;
      _error = null;
      _editingIndex = null;
      _reportedLoadState = null;
      _followUpController.clear();
      _lookupId++;
    }
    _auto();
  }

  @override
  void dispose() {
    _request?.close();
    _followUpController.removeListener(_onComposerChanged);
    _followUpController.dispose();
    _editController.dispose();
    _followUpFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onComposerChanged() {
    if (mounted) setState(() {});
  }

  KeyEventResult _handleFollowUpKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      final composing = _followUpController.value.composing;
      if (composing.isValid && !composing.isCollapsed) {
        return KeyEventResult.ignored;
      }
      if (!_streaming && _followUpController.text.trim().isNotEmpty) {
        _sendFollowUp();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _auto() {
    if (!widget.active ||
        _messages.isNotEmpty ||
        _streaming ||
        _error != null) {
      return;
    }
    final provider = widget.config.provider.trim().toLowerCase();
    final model = widget.config.model.trim();
    if (provider.isNotEmpty && model.isNotEmpty) {
      final hit = ref
          .read(apiCacheProvider)
          .find(
            service: provider,
            model: model,
            prompt: _initialPrompt,
            options: widget.config.cacheOptionsSignatureFor(widget.word),
          );
      if (hit != null && hit.messages.isNotEmpty) {
        _messages = List<AiMessage>.of(hit.messages);
        _fromCache = true;
        _reportLoadState(WebLoadState.ready);
        final cacheKey = hit.key;
        scheduleMicrotask(() {
          if (mounted) {
            unawaited(ref.read(apiCacheProvider.notifier).touch(cacheKey));
          }
        });
        return;
      }
    }
    _startInitial(forceRefresh: false, notify: false);
  }

  void _startInitial({required bool forceRefresh, bool notify = true}) {
    _streamHistory(
      [AiMessage.user(_initialPrompt)],
      checkCache: !forceRefresh,
      scrollToBottom: false,
      notify: notify,
    );
  }

  void _sendFollowUp() {
    final text = _followUpController.text.trim();
    if (text.isEmpty || _streaming) return;
    _followUpController.clear();
    final base = _completedMessages();
    final nextHistory = [...base, AiMessage.user(text)];
    _streamHistory(nextHistory, checkCache: false, scrollToBottom: true);
  }

  void _startEdit(int index) {
    if (_streaming || index < 0 || index >= _messages.length) return;
    if (!_messages[index].isUser) return;
    _editController.text = _messages[index].content;
    setState(() {
      _editingIndex = index;
      if (index == 0) _showFirstPrompt = true;
    });
  }

  void _cancelEdit() {
    setState(() => _editingIndex = null);
  }

  void _submitEdit(int index) {
    final text = _editController.text.trim();
    if (text.isEmpty || _streaming) return;
    final prefix = _messages.sublist(0, index);
    final nextHistory = [...prefix, AiMessage.user(text)];
    setState(() => _editingIndex = null);
    _streamHistory(nextHistory, checkCache: false, scrollToBottom: index > 0);
    if (index == 0) _scrollToTopSoon();
  }

  void _regenerateAt(int assistantIndex) {
    if (_streaming ||
        assistantIndex <= 0 ||
        assistantIndex >= _messages.length) {
      return;
    }
    final history = _messages.sublist(0, assistantIndex);
    if (history.isEmpty || !history.last.isUser) return;
    _streamHistory(history, checkCache: false, scrollToBottom: false);
  }

  void _regenerateLatest() {
    if (_streaming) return;
    if (_messages.isEmpty) {
      _startInitial(forceRefresh: true);
      return;
    }
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].isUser) {
        _streamHistory(
          _messages.sublist(0, i + 1),
          checkCache: false,
          scrollToBottom: false,
        );
        return;
      }
    }
    _startInitial(forceRefresh: true);
  }

  void _resetChat() {
    if (_streaming) return;
    _showFirstPrompt = false;
    _editingIndex = null;
    _followUpController.clear();
    _startInitial(forceRefresh: true);
    _scrollToTopSoon();
  }

  void _stopStreaming() {
    if (!_streaming) return;
    _request?.close();
    _request = null;
    final trimmed = List<AiMessage>.of(_messages);
    if (trimmed.isNotEmpty &&
        trimmed.last.isAssistant &&
        trimmed.last.content.trim().isEmpty) {
      trimmed.removeLast();
    }
    setState(() {
      _messages = trimmed;
      _streaming = false;
      _thinking = false;
    });
    // A cut-off answer is not cached, or it would come back as a whole one.
    _reportLoadState(WebLoadState.ready);
  }

  List<AiMessage> _completedMessages() {
    final list = List<AiMessage>.of(_messages);
    while (list.isNotEmpty &&
        list.last.isAssistant &&
        list.last.content.trim().isEmpty) {
      list.removeLast();
    }
    return list;
  }

  void _streamHistory(
    List<AiMessage> history, {
    required bool checkCache,
    required bool scrollToBottom,
    bool notify = true,
  }) {
    _request?.close();
    final current = AiRequest(ref.read(aiProfilesProvider));
    _request = current;
    final token = ++_lookupId;

    final pending = [...history, const AiMessage.assistant("")];
    final assistantIndex = pending.length - 1;
    void applyState() {
      _messages = pending;
      _streaming = true;
      _thinking = false;
      _fromCache = false;
      _error = null;
      _editingIndex = null;
    }

    if (notify) {
      setState(applyState);
    } else {
      applyState();
    }
    _reportLoadState(WebLoadState.loading);
    if (scrollToBottom) _scrollToBottomSoon();
    unawaited(
      _runStream(
        current,
        token,
        history,
        assistantIndex,
        checkCache: checkCache,
      ),
    );
  }

  Future<void> _runStream(
    AiRequest current,
    int token,
    List<AiMessage> history,
    int assistantIndex, {
    required bool checkCache,
  }) async {
    try {
      final target = await current.resolve(widget.config, word: widget.word);
      if (!mounted || _request != current || token != _lookupId) return;
      _resolved = target;

      if (checkCache &&
          history.length == 1 &&
          history.first.content == _initialPrompt) {
        final hit = ref
            .read(apiCacheProvider)
            .find(
              service: target.service.name,
              model: target.model,
              prompt: _initialPrompt,
              options: widget.config.cacheOptionsSignatureFor(widget.word),
            );
        if (hit != null && hit.messages.isNotEmpty) {
          current.close();
          if (_request == current) _request = null;
          unawaited(ref.read(apiCacheProvider.notifier).touch(hit.key));
          setState(() {
            _messages = List<AiMessage>.of(hit.messages);
            _streaming = false;
            _thinking = false;
            _fromCache = true;
          });
          _reportLoadState(WebLoadState.ready);
          return;
        }
      }

      final buffer = StringBuffer();
      await for (final delta in current.streamChatResolved(
        target,
        history,
        onThinking: () {
          if (mounted &&
              _request == current &&
              token == _lookupId &&
              !_thinking) {
            setState(() => _thinking = true);
          }
        },
      )) {
        if (!mounted || _request != current || token != _lookupId) return;
        buffer.write(delta);
        final updated = List<AiMessage>.of(_messages);
        if (assistantIndex < updated.length) {
          updated[assistantIndex] = AiMessage.assistant(buffer.toString());
        }
        setState(() {
          _messages = updated;
          _thinking = false;
        });
      }

      if (!mounted || _request != current || token != _lookupId) return;
      final finalText = buffer.toString().trim();
      final finished = List<AiMessage>.of(_messages);
      if (finalText.isEmpty) {
        if (assistantIndex < finished.length) finished.removeAt(assistantIndex);
      } else if (assistantIndex < finished.length) {
        finished[assistantIndex] = AiMessage.assistant(finalText);
      }
      _request = null;
      setState(() {
        _messages = finished;
        _streaming = false;
        _thinking = false;
      });
      _reportLoadState(WebLoadState.ready);
      _saveToCacheIfPossible(finished);
    } catch (err) {
      if (!mounted || _request != current || token != _lookupId) return;
      final cleaned = List<AiMessage>.of(_messages);
      if (assistantIndex < cleaned.length &&
          cleaned[assistantIndex].isAssistant &&
          cleaned[assistantIndex].content.trim().isEmpty) {
        cleaned.removeAt(assistantIndex);
      }
      _request = null;
      setState(() {
        _messages = cleaned;
        _streaming = false;
        _thinking = false;
        _error = err;
      });
      _reportLoadState(WebLoadState.error);
    }
  }

  void _saveToCacheIfPossible(List<AiMessage> messages) {
    final hasAssistant = messages.any(
      (m) => m.isAssistant && m.content.trim().isNotEmpty,
    );
    if (!hasAssistant) return;
    final service =
        _resolved?.service.name ?? widget.config.provider.trim().toLowerCase();
    final model = _resolved?.model ?? widget.config.model.trim();
    if (service.isEmpty || model.isEmpty) return;
    unawaited(
      ref
          .read(apiCacheProvider.notifier)
          .put(
            query: widget.word,
            dictionaryName: widget.dictionaryName,
            service: service,
            model: model,
            prompt: _initialPrompt,
            options: widget.config.cacheOptionsSignatureFor(widget.word),
            messages: messages,
          ),
    );
  }

  void _scrollToTopSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(0);
    });
  }

  void _scrollToBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  void _copyText(String text) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    if (!mounted) return;
    final s = Strings.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.apiCopied),
          duration: const Duration(milliseconds: 1400),
        ),
      );
  }

  String _errorMessage(Strings s, Object err) => switch (err) {
    ApiStatus(:final summary) => summary,
    AiFailure.setup => s.apiSetup,
    AiFailure.network => s.apiNetwork,
    AiFailure.response => s.apiResponse,
    _ => s.apiStorage,
  };

  bool _isMobile(BuildContext context) => switch (Theme.of(context).platform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => true,
    _ => false,
  };

  int _fontStep(BuildContext context) =>
      _isMobile(context) ? mobileApiFontSizeStep : desktopApiFontSizeStep;

  void _stepFontSize(int delta) {
    final mobile = _isMobile(context);
    final current = ref
        .read(settingsProvider)
        .effectiveApiFontSize(mobile: mobile);
    final next = (current + delta).clamp(minApiFontSize, maxApiFontSize);
    if (next == current) return;
    final defaultSize = mobile
        ? defaultMobileApiFontSize
        : defaultDesktopApiFontSize;
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .change((s) => s.withApiFontSize(next == defaultSize ? null : next)),
    );
  }

  void _resetFontSize() {
    if (ref.read(settingsProvider).apiFontSize == null) return;
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .change((s) => s.withApiFontSize(null)),
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!HardwareKeyboard.instance.isControlPressed) return;
    if (event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (signal) {
      final scroll = signal as PointerScrollEvent;
      final step = _fontStep(context);
      _stepFontSize(scroll.scrollDelta.dy < 0 ? step : -step);
    });
  }

  MarkdownStyleSheet _markdownStyle(Palette p, int bodySize) {
    final base = bodySize.toDouble();
    final codeSize = math.max(12, bodySize - 2).toDouble();
    final body = TextStyle(
      fontSize: base,
      height: 1.65,
      color: p.ink,
      fontFamilyFallback: bodyFonts,
    );
    final heading = TextStyle(
      color: p.ink,
      fontWeight: FontWeight.w600,
      fontFamily: headingFonts.first,
      fontFamilyFallback: [...headingFonts.skip(1), ...bodyFonts],
    );
    return MarkdownStyleSheet(
      p: body,
      pPadding: const EdgeInsets.only(bottom: 8),
      h1: heading.copyWith(fontSize: base + 6, height: 1.35),
      h1Padding: const EdgeInsets.only(top: 10, bottom: 6),
      h2: heading.copyWith(fontSize: base + 4, height: 1.4),
      h2Padding: const EdgeInsets.only(top: 10, bottom: 6),
      h3: heading.copyWith(fontSize: base + 2, height: 1.45),
      h3Padding: const EdgeInsets.only(top: 8, bottom: 4),
      h4: heading.copyWith(fontSize: base, height: 1.5),
      h5: heading.copyWith(fontSize: base, height: 1.5),
      h6: heading.copyWith(fontSize: base, height: 1.5, color: p.inkSoft),
      em: body.copyWith(fontStyle: FontStyle.italic),
      strong: body.copyWith(fontWeight: FontWeight.w600),
      del: body.copyWith(decoration: TextDecoration.lineThrough),
      a: body.copyWith(
        color: const Color(0xFF2277CC),
        decoration: TextDecoration.underline,
        decorationColor: const Color(0xFF2277CC),
      ),
      code: TextStyle(
        fontSize: codeSize,
        height: 1.5,
        color: p.ink,
        backgroundColor: p.raised,
        fontFamily: "Consolas",
        fontFamilyFallback: const ["JetBrains Mono", "monospace"],
      ),
      codeblockPadding: const EdgeInsets.all(12),
      codeblockDecoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.line),
      ),
      blockquote: body.copyWith(color: p.inkSoft),
      blockquotePadding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      blockquoteDecoration: BoxDecoration(
        color: p.raised.withValues(alpha: 0.5),
        border: Border(left: BorderSide(color: p.gold, width: 3)),
      ),
      listBullet: body.copyWith(color: p.inkSoft),
      listIndent: 20,
      blockSpacing: 8,
      tableHead: body.copyWith(fontWeight: FontWeight.w600, fontSize: base),
      tableBody: body.copyWith(fontSize: base),
      tableBorder: TableBorder.all(color: p.line, width: 1),
      tableHeadCellsDecoration: BoxDecoration(color: p.raised),
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      tableHeadCellsPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line, width: 1)),
      ),
    );
  }

  Widget _buildInitialPromptHeader(
    Strings s,
    Palette palette,
    AiMessage message,
  ) {
    final editing = _editingIndex == 0;
    if (editing) {
      return _buildInlineEditor(s, palette, 0);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            InkWell(
              key: const ValueKey("apiFirstPromptToggle"),
              borderRadius: BorderRadius.circular(6),
              onTap: () => setState(() => _showFirstPrompt = !_showFirstPrompt),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showFirstPrompt
                          ? Icons.expand_more
                          : Icons.chevron_right,
                      size: 16,
                      color: palette.inkSoft,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      s.apiFirstPrompt,
                      style: TextStyle(fontSize: 12, color: palette.inkSoft),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            if (!_streaming)
              TextButton(
                key: const ValueKey("apiEditMsg_0"),
                onPressed: () => _startEdit(0),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 28),
                  foregroundColor: palette.inkSoft,
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: Text(s.apiEdit),
              ),
          ],
        ),
        if (_showFirstPrompt)
          Container(
            margin: const EdgeInsets.only(top: 4, bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.raised,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.line),
            ),
            child: SelectionArea(
              child: Text(
                message.content,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: palette.inkSoft,
                ),
              ),
            ),
          )
        else
          const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildInlineEditor(Strings s, Palette palette, int index) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey("apiEditInput"),
            controller: _editController,
            autofocus: true,
            minLines: 2,
            maxLines: 8,
            style: TextStyle(fontSize: 14, color: palette.ink, height: 1.5),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.all(10),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: _cancelEdit, child: Text(s.cancel)),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey("apiEditSendBtn"),
                onPressed: () => _submitEdit(index),
                child: Text(s.apiEditSend),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFollowUpUserMessage(
    Strings s,
    Palette palette,
    int index,
    AiMessage message,
    int bodySize,
  ) {
    if (_editingIndex == index) {
      return _buildInlineEditor(s, palette, index);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: palette.raised,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.line),
              ),
              child: SelectionArea(
                child: Text(
                  message.content,
                  style: TextStyle(
                    fontSize: bodySize.toDouble(),
                    height: 1.55,
                    color: palette.ink,
                  ),
                ),
              ),
            ),
          ),
          if (!_streaming)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: TextButton(
                key: ValueKey("apiEditMsg_$index"),
                onPressed: () => _startEdit(index),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 26),
                  foregroundColor: palette.inkSoft,
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: Text(s.apiEdit),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAssistantMessage(
    Strings s,
    Palette palette,
    MarkdownStyleSheet mdStyle,
    int index,
    AiMessage message,
  ) {
    final isActiveStream = _streaming && index == _messages.length - 1;
    if (isActiveStream && message.content.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            if (_thinking) ...[
              const SizedBox(width: 8),
              Text(
                s.apiThinking,
                key: const ValueKey("apiThinkingIndicator"),
                style: TextStyle(fontSize: 12, color: palette.inkSoft),
              ),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionArea(
            child: MarkdownBody(
              data: normalizeCjkMarkdown(message.content),
              styleSheet: mdStyle,
              fitContent: false,
              softLineBreak: true,
              onTapLink: (_, href, _) {
                if (href != null && href.isNotEmpty) _copyText(href);
              },
            ),
          ),
          if (!isActiveStream && message.content.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  TextButton.icon(
                    key: ValueKey("apiCopyMsg_$index"),
                    onPressed: () => _copyText(message.content),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 28),
                      foregroundColor: palette.inkSoft,
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    icon: const Icon(Icons.content_copy_outlined, size: 14),
                    label: Text(s.apiCopy),
                  ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    key: ValueKey("apiRegenMsg_$index"),
                    onPressed: _streaming ? null : () => _regenerateAt(index),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 28),
                      foregroundColor: palette.inkSoft,
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    icon: const Icon(Icons.refresh, size: 14),
                    label: Text(s.apiRegenerate),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    Strings s,
    Palette palette,
    int fontSize,
    int defaultFontSize,
  ) {
    final modelLabel = (_resolved?.model ?? widget.config.model).trim();
    final hasExtraTurns =
        _messages.length > 2 ||
        (_messages.isNotEmpty && _messages.first.content != _initialPrompt);
    final zoomPct = (fontSize * 100 / defaultFontSize).round();
    final canZoomOut = fontSize > minApiFontSize;
    final canZoomIn = fontSize < maxApiFontSize;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 10, 4),
      child: Row(
        children: [
          if (_fromCache) ...[
            Container(
              key: const ValueKey("apiCachedBadge"),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: palette.raised,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                s.apiCached,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: palette.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (modelLabel.isNotEmpty)
            Expanded(
              child: Text(
                modelLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: palette.inkSoft),
              ),
            )
          else
            const Spacer(),
          IconButton(
            key: const ValueKey("apiZoomOut"),
            tooltip: s.apiZoomOut,
            onPressed: canZoomOut
                ? () => _stepFontSize(-_fontStep(context))
                : null,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 28),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.remove,
              size: 14,
              color: canZoomOut
                  ? palette.inkSoft
                  : palette.inkSoft.withValues(alpha: 0.35),
            ),
          ),
          Tooltip(
            message: s.apiZoomReset,
            child: InkWell(
              key: const ValueKey("apiZoomReset"),
              borderRadius: BorderRadius.circular(6),
              onTap: fontSize == defaultFontSize ? null : _resetFontSize,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Text(
                  "$zoomPct%",
                  style: TextStyle(
                    fontSize: 12,
                    color: fontSize == defaultFontSize
                        ? palette.inkSoft
                        : palette.ink,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey("apiZoomIn"),
            tooltip: s.apiZoomIn,
            onPressed: canZoomIn
                ? () => _stepFontSize(_fontStep(context))
                : null,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 28),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.add,
              size: 14,
              color: canZoomIn
                  ? palette.inkSoft
                  : palette.inkSoft.withValues(alpha: 0.35),
            ),
          ),
          const SizedBox(width: 4),
          if (hasExtraTurns)
            TextButton(
              key: const ValueKey("apiResetChat"),
              onPressed: _streaming ? null : _resetChat,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
                foregroundColor: palette.inkSoft,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: Text(s.apiResetChat),
            ),
          TextButton.icon(
            key: const ValueKey("apiRegenerate"),
            onPressed: _streaming ? null : _regenerateLatest,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 30),
              textStyle: const TextStyle(fontSize: 12),
            ),
            icon: const Icon(Icons.refresh, size: 15),
            label: Text(s.apiRegenerate),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(Strings s, Palette palette) {
    final canSend = !_streaming && _followUpController.text.trim().isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: palette.apiCanvas,
        border: Border(top: BorderSide(color: palette.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey("apiFollowUpInput"),
                  controller: _followUpController,
                  focusNode: _followUpFocus,
                  enabled: !_streaming,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  style: TextStyle(fontSize: 14, color: palette.ink),
                  decoration: InputDecoration(
                    hintText: s.apiFollowUpHint,
                    hintStyle: TextStyle(fontSize: 14, color: palette.inkSoft),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (_streaming)
                OutlinedButton.icon(
                  key: const ValueKey("apiStopBtn"),
                  onPressed: _stopStreaming,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.stop_rounded, size: 16),
                  label: Text(s.apiStop),
                )
              else
                FilledButton(
                  key: const ValueKey("apiFollowUpSend"),
                  onPressed: canSend ? _sendFollowUp : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(40, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Icon(Icons.arrow_upward_rounded, size: 18),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final mobile = _isMobile(context);
    final defaultFontSize = mobile
        ? defaultMobileApiFontSize
        : defaultDesktopApiFontSize;
    final fontSize = ref.watch(
      settingsProvider.select((v) => v.effectiveApiFontSize(mobile: mobile)),
    );
    final hasAssistantContent = _messages.any(
      (m) => m.isAssistant && m.content.trim().isNotEmpty,
    );

    // Pure initial loading spinner before first delta arrives.
    if (_streaming && !hasAssistantContent && _messages.length <= 2) {
      return ColoredBox(
        color: palette.apiCanvas,
        child: Column(
          children: [
            _buildTopBar(s, palette, fontSize, defaultFontSize),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    if (_thinking) ...[
                      const SizedBox(height: 12),
                      Text(
                        s.apiThinking,
                        key: const ValueKey("apiThinkingIndicator"),
                        style: TextStyle(fontSize: 12, color: palette.inkSoft),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _buildComposer(s, palette),
          ],
        ),
      );
    }

    // Pure initial error before any assistant turn succeeded.
    if (_error != null && !hasAssistantContent) {
      final message = _errorMessage(s, _error!);
      return ColoredBox(
        color: palette.apiCanvas,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SelectionArea(
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: palette.ink),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => _startInitial(forceRefresh: false),
                  child: Text(s.tryAgain),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () =>
                      openApiSettings(context, widget.config.provider),
                  child: Text(s.apiSettings),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Idle empty state (e.g. tab not yet active).
    if (_messages.isEmpty) {
      return ColoredBox(
        color: palette.apiCanvas,
        child: const SizedBox.expand(),
      );
    }

    final mdStyle = _markdownStyle(palette, fontSize);
    final step = _fontStep(context);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _stepFontSize(step),
        const SingleActivator(LogicalKeyboardKey.add, control: true): () =>
            _stepFontSize(step),
        const SingleActivator(
          LogicalKeyboardKey.numpadAdd,
          control: true,
        ): () =>
            _stepFontSize(step),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _stepFontSize(-step),
        const SingleActivator(
          LogicalKeyboardKey.numpadSubtract,
          control: true,
        ): () =>
            _stepFontSize(-step),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true):
            _resetFontSize,
        const SingleActivator(LogicalKeyboardKey.numpad0, control: true):
            _resetFontSize,
      },
      child: ColoredBox(
        color: palette.apiCanvas,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(s, palette, fontSize, defaultFontSize),
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerSignal: _handlePointerSignal,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 860),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < _messages.length; i++) ...[
                              if (i == 0 && _messages[i].isUser)
                                _buildInitialPromptHeader(
                                  s,
                                  palette,
                                  _messages[i],
                                )
                              else if (_messages[i].isUser)
                                _buildFollowUpUserMessage(
                                  s,
                                  palette,
                                  i,
                                  _messages[i],
                                  fontSize,
                                )
                              else
                                _buildAssistantMessage(
                                  s,
                                  palette,
                                  mdStyle,
                                  i,
                                  _messages[i],
                                ),
                            ],
                            if (_error != null)
                              Container(
                                key: const ValueKey("apiInlineError"),
                                margin: const EdgeInsets.only(top: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: palette.raised,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: palette.line),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline,
                                      size: 16,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _errorMessage(s, _error!),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: palette.ink,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _regenerateLatest,
                                      child: Text(s.tryAgain),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _buildComposer(s, palette),
          ],
        ),
      ),
    );
  }
}
