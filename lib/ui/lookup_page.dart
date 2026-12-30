// The lookup page: a search box, the preset in use, and one tab for each
// dictionary of that preset.

import "dart:async";
import "dart:math" as math;

import "package:dictbund/data/library.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/api_result.dart";
import "package:dictbund/ui/css_workbench.dart";
import "package:dictbund/ui/history_page.dart";
import "package:dictbund/ui/mdx_result.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/language_picker.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/preload_window.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class LookupPage extends ConsumerStatefulWidget {
  final ValueChanged<String>? onQueryChanged;

  /// Set in the popup, which has no other pages to switch to.
  final VoidCallback? onOpenFullApp;

  /// The popup's own bar, shown in place of the search row. It is given the
  /// preset picker when there is more than one preset to choose from.
  final Widget Function(Widget? presetPicker, Widget? baseFormButton)?
  popupHeader;
  const LookupPage({
    super.key,
    this.onQueryChanged,
    this.onOpenFullApp,
    this.popupHeader,
  });

  @override
  ConsumerState<LookupPage> createState() => _LookupPageState();
}

class _LookupPageState extends ConsumerState<LookupPage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  StreamSubscription<ExternalLookupEvent>? _externalSub;
  LookupText _lookupText = LookupText.empty;
  bool _useBaseForm = true;
  String? _choice;

  @override
  void initState() {
    super.initState();
    _externalSub = DesktopHotkeys.instance.events.listen(_handleExternalEvent);
    HardwareKeyboard.instance.addHandler(_handleKey);
    final pending = DesktopHotkeys.instance.takePending();
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleExternalEvent(pending);
      });
    }
  }

  void _clearSearch() {
    _controller.clear();
    _focus.requestFocus();
  }

  /// Whether Esc belongs to this page: it is the page being shown, with no
  /// menu, dialog or other page above it. The popup closes in its own way.
  bool get _takesEscape =>
      mounted &&
      widget.popupHeader == null &&
      ref.read(pageIndexProvider) == 0 &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  /// Esc does the same as the clear button, wherever the focus is.
  bool _handleKey(KeyEvent event) {
    const escape = SingleActivator(
      LogicalKeyboardKey.escape,
      includeRepeats: false,
    );
    if (!escape.accepts(event, HardwareKeyboard.instance)) return false;
    // An input method uses Esc to drop what is being typed.
    if (_controller.value.isComposingRangeValid || !_takesEscape) return false;
    _clearSearch();
    return true;
  }

  /// Esc pressed inside an embedded page, which has the keyboard focus of the
  /// window then and has to give it back.
  void _escapeFromPage() {
    if (!_takesEscape) return;
    _controller.clear();
    _focusSearch(nextFrame: _focus.hasFocus);
  }

  /// Takes the keyboard back from an embedded page and selects the search
  /// text. With [nextFrame] it waits until the search box is on stage, or
  /// until its text input is attached again after losing the focus.
  void _focusSearch({required bool nextFrame}) {
    void focus() {
      if (!mounted) return;
      unawaited(DesktopHotkeys.instance.focusView());
      _focus.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
      unawaited(SystemChannels.textInput.invokeMethod<void>("TextInput.show"));
    }

    if (nextFrame) {
      if (_focus.hasFocus) _focus.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) => focus());
    } else {
      focus();
    }
    WidgetsBinding.instance.scheduleFrame();
  }

  void _handleExternalEvent(ExternalLookupEvent event) {
    if (!mounted) return;
    switch (event) {
      case SummonLookupEvent(:final inForeground):
        final onLookupTab = ref.read(pageIndexProvider) == 0;
        final hasOverlay = Navigator.of(context, rootNavigator: true).canPop();
        if (inForeground && onLookupTab && !hasOverlay && _focus.hasFocus) {
          unawaited(DesktopHotkeys.instance.minimize());
          return;
        }
        ref.read(pageIndexProvider.notifier).set(0);
        Navigator.of(
          context,
          rootNavigator: true,
        ).popUntil((route) => route.isFirst);
        unawaited(DesktopHotkeys.instance.focusView());
        _focusSearch(nextFrame: !onLookupTab || hasOverlay || _focus.hasFocus);
      case LookupTextEvent(:final text):
        final trimmed = text.trim();
        if (trimmed.isEmpty) return;
        final onLookupTab = ref.read(pageIndexProvider) == 0;
        final hasOverlay = Navigator.of(context, rootNavigator: true).canPop();
        ref.read(pageIndexProvider.notifier).set(0);
        Navigator.of(
          context,
          rootNavigator: true,
        ).popUntil((route) => route.isFirst);
        _controller.text = trimmed;
        _lookup(trimmed);
        void selectSearch() {
          if (!mounted) return;
          unawaited(DesktopHotkeys.instance.focusView());
          // On a phone this would raise the keyboard over the result.
          if (_device == PresetDevice.desktop) _focus.requestFocus();
          _controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _controller.text.length,
          );
        }

        if (!onLookupTab || hasOverlay) {
          WidgetsBinding.instance.addPostFrameCallback((_) => selectSearch());
          WidgetsBinding.instance.scheduleFrame();
        } else {
          selectSearch();
          WidgetsBinding.instance.scheduleFrame();
        }
    }
  }

  @override
  void dispose() {
    unawaited(_externalSub?.cancel());
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _lookup(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    widget.onQueryChanged?.call(query);
    final analysis = ref.read(wordAnalyzerProvider).analyze(query);
    setState(() {
      _lookupText = analysis;
      _choice = null;
    });
    final kind = PresetTextKind.forText(query);
    final matches = ref
        .read(libraryProvider)
        .matchingPresets(kind, analysis.languages, _device);
    final language =
        matches.isNotEmpty && matches.first.rule.language.isNotEmpty
        ? matches.first.rule.language
        : (analysis.languages.isNotEmpty ? analysis.languages.first : "");
    final canonical = _useBaseForm ? analysis.baseFor(language) : query;
    unawaited(
      ref
          .read(historyProvider.notifier)
          .record(
            original: query,
            canonical: canonical,
            language: language,
            kind: kind,
          ),
    );
  }

  PresetDevice get _device => switch (Theme.of(context).platform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => PresetDevice.mobile,
    _ => PresetDevice.desktop,
  };

  /// Whether this page itself could switch; the popup opens the app instead.
  bool _goToPage(int index) {
    if (widget.onOpenFullApp case final open?) {
      open();
      return false;
    }
    ref.read(pageIndexProvider.notifier).set(index);
    return true;
  }

  Future<void> _openHistory() async {
    // Unfocus before pushing so Navigator's route focus restoration does not
    // re-focus the search box and pop up the mobile soft keyboard on return.
    _focus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await openHistoryPage(context);
    if (!mounted) return;
    _focus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focus.unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
    if (picked == null || picked.trim().isEmpty) return;
    _controller.text = picked;
    _lookup(picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final library = ref.watch(libraryProvider);
    final query = _lookupText.original;
    final languages = _lookupText.languages;
    final device = _device;
    final settings = ref.watch(settingsProvider);
    final webPreloadLimit = settings.effectiveWebPreloadLimit(
      mobile: device == PresetDevice.mobile,
    );
    final kind = PresetTextKind.forText(query);
    final matches = query.isEmpty
        ? <Preset>[]
        : library.matchingPresets(kind, languages, device);
    final selected =
        matches.where((p) => p.id == _choice).firstOrNull ??
        matches.firstOrNull;
    final base = selected == null
        ? query
        : _lookupText.baseFor(selected.rule.language);
    final preview = base != query ? "$query → $base" : null;
    void setBaseForm(bool value) => setState(() => _useBaseForm = value);
    final info = [
      if (languages.isEmpty)
        s.unknownLanguage
      else
        languages.map((code) => languageLabel(context, code)).join(" / "),
      kind.label(s),
      device.label(s),
    ].join(" · ");
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    final logo = BookLogo(size: wide ? 176 : 136);
    final history = ref.watch(historyProvider);
    final Widget body;
    if (library.dictionaries.isEmpty) {
      body = EmptyState(
        title: s.noDictionariesTitle,
        ornament: logo,
        message: s.noDictionariesMessage,
        actions: [
          FilledButton(
            key: const ValueKey("lookupOpenSync"),
            onPressed: () => unawaited(openSyncPage(context)),
            child: Text(s.importFromSync),
          ),
          OutlinedButton(
            onPressed: () {
              if (_goToPage(1)) unawaited(showAddDictionarySheet(context, ref));
            },
            child: Text(s.addDictionary),
          ),
        ],
      );
    } else if (query.isEmpty) {
      final recent = history.byRecent().take(12).toList();
      body = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                logo,
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const GoldRule(width: 120),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in recent)
                        ActionChip(
                          label: Text(
                            entry.count > 1
                                ? "${entry.word} · ×${entry.count}"
                                : entry.word,
                          ),
                          onPressed: () {
                            _focus.unfocus();
                            _controller.text = entry.word;
                            _lookup(entry.word);
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    } else {
      final localFiles = ref.watch(localFilesProvider);
      final dictionaries = [
        if (selected != null)
          for (final d in library.dictionariesFor(selected))
            if (!isMissingHere(d, localFiles)) d,
      ];
      body = dictionaries.isEmpty
          ? EmptyState(
              title: selected == null ? s.noMatch : s.presetEmptyTitle,
              message: selected == null ? info : s.presetEmptyMessage,
              ornament: null,
              actions: [
                OutlinedButton(
                  onPressed: () => _goToPage(2),
                  child: Text(s.openPresets),
                ),
              ],
            )
          : ResultTabs(
              key: ValueKey(dictionaries.map((d) => d.id).join(",")),
              query: _useBaseForm ? base : query,
              webPreloadLimit: webPreloadLimit,
              localWebViewLimit: device == PresetDevice.mobile
                  ? defaultMobileLocalWebViewLimit
                  : defaultDesktopLocalWebViewLimit,
              onLookup: (word) {
                if (word.trim().isEmpty) return;
                _controller.text = word;
                _lookup(word);
              },
              onEscape: _escapeFromPage,
              dictionaries: dictionaries,
            );
    }
    final popupHeader = widget.popupHeader;
    final picker = selected == null
        ? null
        : PresetPicker(
            matches: matches,
            current: selected,
            info: info,
            compact: popupHeader != null,
            onSelected: (id) => setState(() => _choice = id),
          );
    if (popupHeader != null) {
      return Scaffold(
        body: Column(
          children: [
            popupHeader(
              matches.length > 1 ? picker : null,
              // Only for a word that has another base form.
              preview == null
                  ? null
                  : _WordSwitch(
                      word: _useBaseForm ? base : query,
                      preview: preview,
                      onPressed: () => setBaseForm(!_useBaseForm),
                    ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: TextField(
                      key: const ValueKey("searchField"),
                      controller: _controller,
                      focusNode: _focus,
                      textAlignVertical: TextAlignVertical.center,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (value) {
                        _lookup(value);
                        if (device == PresetDevice.desktop &&
                            value.trim().isNotEmpty) {
                          _focus.requestFocus();
                          _controller.selection = TextSelection(
                            baseOffset: 0,
                            extentOffset: _controller.text.length,
                          );
                        }
                      },
                      decoration: InputDecoration(
                        hintText: s.searchHint,
                        isDense: true,
                        contentPadding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                        suffixIconConstraints: const BoxConstraints(
                          minHeight: 44,
                          maxHeight: 44,
                        ),
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _controller,
                                builder: (context, value, child) =>
                                    value.text.isEmpty
                                    ? SizedBox(
                                        width: 38,
                                        height: 44,
                                        child: IconButton(
                                          key: const ValueKey("openHistory"),
                                          tooltip: s.history,
                                          icon: const Icon(
                                            Icons.history,
                                            size: 19,
                                          ),
                                          padding: EdgeInsets.zero,
                                          onPressed: () =>
                                              unawaited(_openHistory()),
                                        ),
                                      )
                                    : child!,
                                child: SizedBox(
                                  width: 38,
                                  height: 44,
                                  child: IconButton(
                                    key: const ValueKey("clearSearch"),
                                    tooltip: MaterialLocalizations.of(context)
                                        .deleteButtonTooltip,
                                    icon: const Icon(Icons.close, size: 18),
                                    padding: EdgeInsets.zero,
                                    onPressed: _clearSearch,
                                  ),
                                ),
                              ),
                              _BaseFormButton(
                                enabled: _useBaseForm,
                                preview: preview,
                                onChanged: setBaseForm,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (picker != null) ...[const SizedBox(width: 8), picker],
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// The label never changes and a tick says whether it is on, so that it cannot
/// be read as an action. Keep the width independent of both the state and the
/// query, and put the full transformation in the tooltip.
class _BaseFormButton extends StatelessWidget {
  final bool enabled;
  final String? preview;
  final ValueChanged<bool> onChanged;
  const _BaseFormButton({
    required this.enabled,
    required this.preview,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final width = Localizations.localeOf(context).languageCode == "zh"
        ? 56.0
        : 64.0;
    final button = Semantics(
      toggled: enabled,
      child: TextButton(
        key: const ValueKey("lemmaSwitch"),
        style: TextButton.styleFrom(
          foregroundColor: enabled ? palette.ink : palette.inkSoft,
          backgroundColor: enabled ? palette.raised : palette.paper,
          side: BorderSide(color: palette.line),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          fixedSize: Size(width, 30),
          minimumSize: Size.zero,
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontSize: 12, fontWeight: FontWeight.w400),
        ),
        onPressed: () => onChanged(!enabled),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (enabled) ...[
                const Icon(Icons.check, size: 14),
                const SizedBox(width: 2),
              ],
              Text(s.lemmaLabel, maxLines: 1),
            ],
          ),
        ),
      ),
    );
    if (preview == null) return button;
    return Tooltip(message: "${s.baseForm} · $preview", child: button);
  }
}

/// For the popup, which has no search box: names the word being looked up, and
/// switches between the selected form and its base form.
class _WordSwitch extends StatelessWidget {
  final String word;
  final String preview;
  final VoidCallback onPressed;
  const _WordSwitch({
    required this.word,
    required this.preview,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Tooltip(
      message: "${Strings.of(context).baseForm} · $preview",
      child: TextButton(
        key: const ValueKey("lemmaSwitch"),
        style: TextButton.styleFrom(
          foregroundColor: palette.inkSoft,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: const Size(48, 36),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: MiddleEllipsisText(
                word,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: palette.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.swap_horiz, size: 16),
          ],
        ),
      ),
    );
  }
}

/// One line that leaves out the middle when it is too long. German forms mostly
/// differ at the end, which an ordinary ellipsis would hide.
class MiddleEllipsisText extends StatelessWidget {
  final String text;
  final TextStyle style;
  const MiddleEllipsisText(this.text, {super.key, required this.style});

  /// The longest shortening of [text] that [fits]. The beginning only has to
  /// recall the word, so the rest of the room goes to the end.
  static String shorten(String text, bool Function(String) fits) {
    if (fits(text)) return text;
    for (var from = 4; from < text.length - 1; from++) {
      final short = "${text.substring(0, 3)}…${text.substring(from)}";
      if (fits(short)) return short;
    }
    return "…${text.substring(math.max(0, text.length - 2))}";
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        );
        final short = shorten(text, (candidate) {
          painter
            ..text = TextSpan(text: candidate, style: style)
            ..layout();
          return painter.width <= constraints.maxWidth;
        });
        painter.dispose();
        return Text(short, style: style, maxLines: 1, softWrap: false);
      },
    );
  }
}

/// Shows the preset in use and lets another be picked.
class PresetPicker extends StatelessWidget {
  final List<Preset> matches;
  final Preset current;
  final String info;
  final ValueChanged<String> onSelected;

  /// Lower, for the popup's slim bar.
  final bool compact;
  const PresetPicker({
    super.key,
    required this.matches,
    required this.current,
    required this.info,
    required this.onSelected,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: 14, fontWeight: FontWeight.w400);
    final maxWidth = math.min(MediaQuery.sizeOf(context).width * 0.30, 134.0);
    final label = Text(
      current.name,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final tooltip = "${current.name} · $info";
    if (matches.length == 1) {
      return Tooltip(
        message: tooltip,
        child: ConstrainedBox(
          key: const ValueKey("presetNameOnly"),
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: label,
          ),
        ),
      );
    }
    return PopupMenuButton<String>(
      key: const ValueKey("presetPicker"),
      tooltip: "${s.presetLabel} · $tooltip",
      initialValue: current.id,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final preset in matches)
          CheckedPopupMenuItem(
            value: preset.id,
            checked: preset.id == current.id,
            child: Text(preset.name, style: style),
          ),
      ],
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: compact
            ? const EdgeInsets.fromLTRB(8, 3, 4, 3)
            : const EdgeInsets.fromLTRB(8, 10, 4, 10),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(compact ? 9 : 14),
          border: Border.all(color: palette.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: label),
            const SizedBox(width: 2),
            Icon(Icons.expand_more, size: 18, color: palette.inkSoft),
          ],
        ),
      ),
    );
  }
}

/// One tab for each dictionary. Web dictionaries and AI web dictionaries share
/// a sliding WebView preload window around the current tab (with a short
/// stagger so UI stays smooth) and distant WebView tabs beyond
/// [webPreloadLimit] are released. AI API and local MDX tabs stay outside the
/// WebView quota.
class ResultTabs extends ConsumerStatefulWidget {
  final String query;
  final List<DictionaryEntry> dictionaries;
  final int webPreloadLimit;
  final int localWebViewLimit;

  final ValueChanged<String> onLookup;

  /// Called when Esc is pressed inside an embedded page.
  final VoidCallback? onEscape;
  const ResultTabs({
    super.key,
    required this.query,
    required this.onLookup,
    this.onEscape,
    required this.dictionaries,
    this.webPreloadLimit = defaultDesktopWebPreloadLimit,
    this.localWebViewLimit = defaultDesktopLocalWebViewLimit,
  });

  @override
  ConsumerState<ResultTabs> createState() => _ResultTabsState();
}

class _ResultTabsState extends ConsumerState<ResultTabs>
    with SingleTickerProviderStateMixin {
  static const _staggerInterval = Duration(milliseconds: 100);

  late final TabController _tabs = TabController(
    length: widget.dictionaries.length,
    vsync: this,
  )..addListener(_onTab);
  final _mounted = <int>{};
  final _webStates = <int, WebLoadState>{};
  List<int> _localLru = const [];
  List<int> _pendingPreload = const [];
  Timer? _preloadTimer;

  @override
  void initState() {
    super.initState();
    _syncWindow(resetQuery: false);
  }

  @override
  void didUpdateWidget(ResultTabs old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) {
      _syncWindow(resetQuery: true);
    } else if (old.webPreloadLimit != widget.webPreloadLimit ||
        old.localWebViewLimit != widget.localWebViewLimit) {
      _syncWindow(resetQuery: false);
    }
  }

  void _syncWindow({required bool resetQuery}) {
    final current = _tabs.index;
    final kinds = [for (final d in widget.dictionaries) d.kind];
    final targetWeb = computeWebPreloadWindow(
      kinds: kinds,
      currentIndex: current,
      limit: widget.webPreloadLimit,
    );
    final targetWebSet = targetWeb.toSet();
    _localLru = updateLocalWebViewLru(
      recent: _localLru,
      kinds: kinds,
      currentIndex: current,
      limit: widget.localWebViewLimit,
      resetQuery: resetQuery,
    );
    final targetLocalSet = _localLru.toSet();

    // Evict WebView-backed dictionaries (web & AI web) outside the active window,
    // and evict least-recently-used local MDX WebViews beyond localWebViewLimit.
    _mounted.removeWhere((i) {
      final kind = widget.dictionaries[i].kind;
      if (isWebViewKind(kind)) return !targetWebSet.contains(i);
      if (kind == DictionaryKind.local) return !targetLocalSet.contains(i);
      return false;
    });
    _webStates.removeWhere((i, _) => !_mounted.contains(i));

    // When a new word is looked up, every still-mounted WebView tab will reload.
    if (resetQuery) {
      for (final i in _mounted) {
        if (isWebViewKind(widget.dictionaries[i].kind)) {
          _webStates[i] = WebLoadState.loading;
        }
      }
    }

    // All AI API dictionaries in the current preset mount immediately without
    // consuming WebView window quota, so every AI answer is ready in parallel.
    for (var i = 0; i < kinds.length; i++) {
      if (kinds[i] == DictionaryKind.api) {
        _mounted.add(i);
      }
    }

    // Current tab always mounts immediately (0ms).
    if (_mounted.add(current) &&
        isWebViewKind(widget.dictionaries[current].kind)) {
      _webStates[current] = WebLoadState.loading;
    }

    // Queue remaining WebView tabs in priority order with light staggering.
    _pendingPreload = [
      for (final i in targetWeb)
        if (!_mounted.contains(i)) i,
    ];
    _preloadTimer?.cancel();
    _preloadTimer = null;
    if (_pendingPreload.isNotEmpty) {
      _preloadTimer = Timer.periodic(_staggerInterval, (_) => _mountNext());
    }
  }

  void _mountNext() {
    if (!mounted || _pendingPreload.isEmpty) {
      _preloadTimer?.cancel();
      _preloadTimer = null;
      return;
    }
    final next = _pendingPreload.removeAt(0);
    setState(() {
      _mounted.add(next);
      if (isWebViewKind(widget.dictionaries[next].kind)) {
        _webStates[next] = WebLoadState.loading;
      }
    });
    if (_pendingPreload.isEmpty) {
      _preloadTimer?.cancel();
      _preloadTimer = null;
    }
  }

  void _onWebLoadState(int index, WebLoadState state) {
    if (!mounted || !_mounted.contains(index) || _webStates[index] == state) {
      return;
    }
    setState(() => _webStates[index] = state);
  }

  Future<void> _editCss(DictionaryEntry dictionary) async {
    final css = await openCssWorkbench(context, dictionary, word: widget.query);
    if (!mounted || css == null || css == dictionary.web!.css) return;
    await ref.read(libraryProvider.notifier).change((library) {
      final entry = library.dictionary(dictionary.id);
      if (entry == null || entry.web == null) return library;
      return library.updateDictionary(
        entry.copyWith(web: entry.web!.copyWith(css: css)),
      );
    });
  }

  double? _dragWidth;
  void _saveWidth(double? width) {
    setState(() => _dragWidth = null);
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .change((settings) => settings.withDictionaryWidth(width)),
    );
  }

  Set<String> _duplicateNames() {
    final counts = <String, int>{};
    for (final d in widget.dictionaries) {
      counts[d.name] = (counts[d.name] ?? 0) + 1;
    }
    return {
      for (final entry in counts.entries)
        if (entry.value > 1) entry.key,
    };
  }

  double _fitWidth(
    BuildContext context,
    TextStyle style,
    Set<String> duplicateNames,
  ) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    final labelStyle = style.copyWith(fontSize: 12);
    double width = 0;
    for (final dictionary in widget.dictionaries) {
      painter.text = TextSpan(text: dictionary.name, style: style);
      painter.layout();
      var itemWidth = painter.width;
      if (dictionary.label.isNotEmpty &&
          duplicateNames.contains(dictionary.name)) {
        painter.text = TextSpan(text: dictionary.label, style: labelStyle);
        painter.layout();
        itemWidth += 6 + painter.width;
      }
      width = math.max(width, itemWidth);
    }
    painter.dispose();
    // List padding, tile insets, optional load-status dot and rounding.
    return width.ceilToDouble() + 44;
  }

  void _onTab() {
    setState(() {
      _syncWindow(resetQuery: false);
    });
  }

  @override
  void dispose() {
    _preloadTimer?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(pageIndexProvider) == 0;
    final pages = IndexedStack(
      index: _tabs.index,
      sizing: StackFit.expand,
      children: [
        for (final (i, d) in widget.dictionaries.indexed)
          _mounted.contains(i)
              ? KeyedSubtree(
                  key: ValueKey(d.id),
                  child: _result(
                    context,
                    i,
                    d,
                    d.kind == DictionaryKind.api
                        ? visible
                        : visible && _tabs.index == i,
                  ),
                )
              : const SizedBox.shrink(),
      ],
    );
    final duplicateNames = _duplicateNames();
    final palette = Palette.of(context);
    final apiCache = ref.watch(apiCacheProvider);
    final library = ref.watch(libraryProvider);
    bool hasApiCache(DictionaryEntry d) {
      final api = d.web?.api;
      if (api == null) return false;
      return apiCache.hasCandidate(
        prompt: library.questionOf(d, widget.query),
        provider: api.provider,
        model: api.model,
        options: api.cacheOptionsSignature,
      );
    }

    bool isLoadedOrInstant(int i, DictionaryEntry d) {
      if (i == _tabs.index) return true;
      return switch (d.kind) {
        DictionaryKind.local => true,
        DictionaryKind.api => _mounted.contains(i) || hasApiCache(d),
        DictionaryKind.web || DictionaryKind.chat => _mounted.contains(i),
      };
    }

    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      final style = Theme.of(context).textTheme.bodyMedium!
          .copyWith(fontSize: 14, letterSpacing: 0);
      final saved = ref.watch(
        settingsProvider.select((s) => s.dictionaryWidth),
      );
      final limit = math.min(260.0, MediaQuery.sizeOf(context).width * 0.28);
      double bound(double value) => value.clamp(128.0, limit).toDouble();
      final width = bound(
        _dragWidth ?? saved ?? _fitWidth(context, style, duplicateNames),
      );
      return Row(
        children: [
          SizedBox(
            width: width,
            child: ListView(
              key: const ValueKey("dictionaryList"),
              padding: const EdgeInsets.all(6),
              children: [
                for (final (i, d) in widget.dictionaries.indexed)
                  Builder(
                    builder: (context) {
                      final active = isLoadedOrInstant(i, d);
                      final nameColor = active
                          ? palette.ink
                          : palette.inkSoft.withValues(alpha: 0.65);
                      final labelColor = active
                          ? palette.inkSoft
                          : palette.inkSoft.withValues(alpha: 0.50);
                      return GestureDetector(
                        onSecondaryTap:
                            canPreviewCss && d.kind == DictionaryKind.web
                            ? () => unawaited(_editCss(d))
                            : null,
                        child: ListTile(
                          selected: i == _tabs.index,
                          selectedTileColor: palette.accentSoft.withValues(
                            alpha: 0.72,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          contentPadding: const EdgeInsets.only(
                            left: 6,
                            right: 10,
                          ),
                          minTileHeight: 38,
                          title: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: 3,
                                height: 16,
                                margin: const EdgeInsets.only(right: 7),
                                decoration: BoxDecoration(
                                  color: i == _tabs.index
                                      ? palette.accent
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              Expanded(
                                child: DictionaryTitle(
                                  name: d.name,
                                  label: duplicateNames.contains(d.name)
                                      ? d.label
                                      : "",
                                  style: style.copyWith(color: nameColor),
                                  labelColor: labelColor,
                                  gap: 6,
                                ),
                              ),
                              if ((isWebViewKind(d.kind) ||
                                      d.kind == DictionaryKind.api) &&
                                  (_webStates[i] == WebLoadState.loading ||
                                      _webStates[i] == WebLoadState.error)) ...[
                                const SizedBox(width: 6),
                                _WebStatusDot(state: _webStates[i]!),
                              ],
                            ],
                          ),
                          onTap: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            _tabs.index = i;
                          },
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            child: GestureDetector(
              key: const ValueKey("dictionaryDivider"),
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (details) => setState(() {
                _dragWidth = bound((_dragWidth ?? width) + details.delta.dx);
              }),
              onHorizontalDragEnd: (_) {
                if (_dragWidth != null) _saveWidth(_dragWidth);
              },
              onHorizontalDragCancel: () => setState(() => _dragWidth = null),
              onDoubleTap: () => _saveWidth(null),
              child: const SizedBox(
                width: 9,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    VerticalDivider(width: 1),
                    Icon(Icons.drag_indicator, size: 12),
                  ],
                ),
              ),
            ),
          ),

          Expanded(child: pages),
        ],
      );
    }
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: true,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          labelPadding: const EdgeInsets.symmetric(horizontal: 10),
          tabs: [
            for (final (i, d) in widget.dictionaries.indexed)
              Builder(
                builder: (context) {
                  final active = isLoadedOrInstant(i, d);
                  final nameColor = active
                      ? palette.ink
                      : palette.inkSoft.withValues(alpha: 0.65);
                  final labelColor = active
                      ? palette.inkSoft
                      : palette.inkSoft.withValues(alpha: 0.50);
                  return Tab(
                    height: 40,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(d.name, style: TextStyle(color: nameColor)),
                        if (d.label.isNotEmpty &&
                            duplicateNames.contains(d.name)) ...[
                          const SizedBox(width: 4),
                          Text(
                            d.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: labelColor,
                            ),
                          ),
                        ],
                        if ((isWebViewKind(d.kind) ||
                                d.kind == DictionaryKind.api) &&
                            (_webStates[i] == WebLoadState.loading ||
                                _webStates[i] == WebLoadState.error)) ...[
                          const SizedBox(width: 5),
                          _WebStatusDot(state: _webStates[i]!),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
        Expanded(child: pages),
      ],
    );
  }

  Widget _result(
    BuildContext context,
    int index,
    DictionaryEntry dictionary,
    bool active,
  ) {
    final prompt = ref
        .watch(libraryProvider)
        .questionOf(dictionary, widget.query);
    switch (dictionary.kind) {
      case DictionaryKind.web || DictionaryKind.chat:
        return WebDictionaryPage(
          word: widget.query,
          dictionary: dictionary,
          prompt: prompt,
          onLoadStateChanged: (state) => _onWebLoadState(index, state),
          onEscape: widget.onEscape,
        );
      case DictionaryKind.api:
        return ApiResult(
          config: dictionary.web!.api!,
          word: widget.query,
          prompt: prompt,
          dictionaryName: dictionary.name,
          active: active,
          onLoadStateChanged: (state) => _onWebLoadState(index, state),
        );
      case DictionaryKind.local:
        final files = ref.watch(localFilesProvider)[dictionary.mdx];
        if (files == null) {
          return Center(child: Text(Strings.of(context).mdxInvalid));
        }
        return MdxResult(
          key: ValueKey(files),
          word: widget.query,
          files: files,
          onLookup: widget.onLookup,
          onEscape: widget.onEscape,
        );
    }
  }
}

/// Quiet dot shown only while a web dictionary is loading or failed.
class _WebStatusDot extends StatelessWidget {
  final WebLoadState state;
  const _WebStatusDot({required this.state});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final (color, label) = switch (state) {
      WebLoadState.loading => (
        palette.inkSoft.withValues(alpha: 0.38),
        s.webStatusLoading,
      ),
      WebLoadState.ready => (Colors.transparent, s.webStatusReady),
      WebLoadState.error => (
        Theme.of(context).colorScheme.error.withValues(alpha: 0.72),
        s.webStatusError,
      ),
    };
    return Tooltip(
      message: label,
      child: Container(
        key: ValueKey("webStatus_${state.name}"),
        width: 5,
        height: 5,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
