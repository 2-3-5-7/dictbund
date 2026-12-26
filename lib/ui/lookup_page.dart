// The lookup page: a search box, the preset in use, and one tab for each
// dictionary of that preset.

import "dart:async";
import "dart:math" as math;

import "package:dictbund/data/library.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/api_result.dart";
import "package:dictbund/ui/css_workbench.dart";
import "package:dictbund/ui/mdx_result.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/language_picker.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class LookupPage extends ConsumerStatefulWidget {
  const LookupPage({super.key});

  @override
  ConsumerState<LookupPage> createState() => _LookupPageState();
}

class _LookupPageState extends ConsumerState<LookupPage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  LookupText _lookupText = LookupText.empty;
  bool _useBaseForm = true;
  String? _choice;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _lookup(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    final analysis = ref.read(wordAnalyzerProvider).analyze(query);
    setState(() {
      _lookupText = analysis;
      _choice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final library = ref.watch(libraryProvider);
    final query = _lookupText.original;
    final languages = _lookupText.languages;
    final device = switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => PresetDevice.mobile,
      _ => PresetDevice.desktop,
    };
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
    final toggle = _BaseFormButton(
      enabled: _useBaseForm,
      preview: base != query ? "$query → $base" : null,
      onChanged: (value) => setState(() => _useBaseForm = value),
    );
    final info = [
      if (languages.isEmpty)
        s.unknownLanguage
      else
        languages.map((code) => languageLabel(context, code)).join(" / "),
      kind.label(s),
      device.label(s),
    ].join(" · ");
    final logo = MediaQuery.sizeOf(context).width < wideLayoutWidth
        ? const BookLogo()
        : null;
    final Widget body;
    if (library.dictionaries.isEmpty) {
      body = EmptyState(
        title: s.noDictionariesTitle,
        ornament: logo,
        message: s.noDictionariesMessage,
        actions: [
          FilledButton(
            key: const ValueKey("lookupAddBuiltIns"),
            onPressed: () => unawaited(addBuiltInsAndTell(context, ref)),
            child: Text(s.addBuiltIns),
          ),
          OutlinedButton(
            onPressed: () {
              ref.read(pageIndexProvider.notifier).set(1);
              unawaited(showAddDictionarySheet(context, ref));
            },
            child: Text(s.addDictionary),
          ),
        ],
      );
    } else if (query.isEmpty) {
      body = EmptyState(
        title: s.lookupHintTitle,
        message: s.lookupHintMessage,
        ornament: logo,
      );
    } else {
      final dictionaries = selected == null
          ? <DictionaryEntry>[]
          : library.dictionariesFor(selected);
      body = dictionaries.isEmpty
          ? EmptyState(
              title: selected == null ? s.noMatch : s.presetEmptyTitle,
              message: selected == null ? info : s.presetEmptyMessage,
              ornament: null,
              actions: [
                OutlinedButton(
                  onPressed: () => ref.read(pageIndexProvider.notifier).set(2),
                  child: Text(s.openPresets),
                ),
              ],
            )
          : ResultTabs(
              key: ValueKey(dictionaries.map((d) => d.id).join(",")),
              query: _useBaseForm ? base : query,
              onLookup: (word) {
                if (word.trim().isEmpty) return;
                _controller.text = word;
                _lookup(word);
              },
              dictionaries: dictionaries,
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
                  child: LayoutBuilder(
                    builder: (context, bounds) => TextField(
                      key: const ValueKey("searchField"),
                      controller: _controller,
                      focusNode: _focus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _lookup,
                      decoration: InputDecoration(
                        hintText: s.searchHint,
                        // Drop only the decorative icon when typing space is tight.
                        prefixIcon: bounds.maxWidth >= 220
                            ? const Icon(Icons.search, size: 19)
                            : null,
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 32,
                        ),
                        isDense: true,
                        suffixIconConstraints: const BoxConstraints(
                          minHeight: 44,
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
                                    ? const SizedBox.shrink()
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
                                    onPressed: () {
                                      _controller.clear();
                                      _focus.requestFocus();
                                    },
                                  ),
                                ),
                              ),
                              toggle,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (selected != null) ...[
                  const SizedBox(width: 8),
                  PresetPicker(
                    matches: matches,
                    current: selected,
                    info: info,
                    onSelected: (id) => setState(() => _choice = id),
                  ),
                ],
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// The visible label is the current mode. Keep its width independent
/// of the query and put the full transformation in the tooltip.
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
    final label = enabled ? s.lemmaOn : s.lemmaOff;
    final width = Localizations.localeOf(context).languageCode == "zh"
        ? 60.0
        : 72.0;
    return Tooltip(
      message: preview == null ? s.baseForm : "${s.baseForm} · $preview",
      child: Semantics(
        toggled: enabled,
        child: TextButton(
          key: const ValueKey("lemmaSwitch"),
          style: TextButton.styleFrom(
            foregroundColor: enabled
                ? Color.lerp(palette.accent, palette.ink, 0.32)
                : palette.inkSoft,
            backgroundColor: enabled ? palette.accentSoft : Colors.transparent,
            side: enabled ? BorderSide.none : BorderSide(color: palette.line),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            fixedSize: Size(width, 30),
            minimumSize: Size.zero,
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
            textStyle: Theme.of(context).textTheme.labelMedium
                ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          onPressed: () => onChanged(!enabled),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (enabled) ...[
                  const Icon(Icons.check, size: 15),
                  const SizedBox(width: 3),
                ],
                Text(label, maxLines: 1),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the preset in use and lets another be picked.
class PresetPicker extends StatelessWidget {
  final List<Preset> matches;
  final Preset current;
  final String info;
  final ValueChanged<String> onSelected;
  const PresetPicker({
    super.key,
    required this.matches,
    required this.current,
    required this.info,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: 15, fontWeight: FontWeight.w400);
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
        padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(14),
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

/// One tab for each dictionary. A tab's page is built the first time the
/// tab is opened and then kept, so switching back does not load it again.
class ResultTabs extends ConsumerStatefulWidget {
  final String query;
  final List<DictionaryEntry> dictionaries;

  final ValueChanged<String> onLookup;
  const ResultTabs({
    super.key,
    required this.query,
    required this.onLookup,
    required this.dictionaries,
  });

  @override
  ConsumerState<ResultTabs> createState() => _ResultTabsState();
}

class _ResultTabsState extends ConsumerState<ResultTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: widget.dictionaries.length,
    vsync: this,
  )..addListener(_onTab);
  final _opened = <int>{0};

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

  double _fitWidth(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    double width = 0;
    for (final dictionary in widget.dictionaries) {
      painter.text = TextSpan(text: dictionary.name, style: style);
      painter.layout();
      width = math.max(width, painter.width);
    }
    painter.dispose();
    // List padding, tile insets and rounding.
    return width.ceilToDouble() + 34;
  }

  void _onTab() {
    setState(() {
      _opened.add(_tabs.index);
    });
  }

  @override
  void dispose() {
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
          _opened.contains(i)
              ? KeyedSubtree(
                  key: ValueKey(d.id),
                  child: _result(context, d, visible && _tabs.index == i),
                )
              : const SizedBox.shrink(),
      ],
    );
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      final style = Theme.of(context).textTheme.bodyMedium!
          .copyWith(fontSize: 14);
      final saved = ref.watch(
        settingsProvider.select((s) => s.dictionaryWidth),
      );
      final limit = math.min(260.0, MediaQuery.sizeOf(context).width * 0.28);
      double bound(double value) => value.clamp(128.0, limit).toDouble();
      final width = bound(_dragWidth ?? saved ?? _fitWidth(context, style));
      final chinese = Localizations.localeOf(context).languageCode == "zh";
      return Row(
        children: [
          SizedBox(
            width: width,
            child: ListView(
              key: const ValueKey("dictionaryList"),
              padding: const EdgeInsets.all(6),
              children: [
                for (final (i, d) in widget.dictionaries.indexed)
                  GestureDetector(
                    onSecondaryTap:
                        canPreviewCss && d.kind == DictionaryKind.web
                        ? () => unawaited(_editCss(d))
                        : null,
                    child: ListTile(
                      selected: i == _tabs.index,
                      selectedTileColor: Palette.of(context).accentSoft,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                      ),
                      minTileHeight: 40,
                      title: Tooltip(
                        message: canPreviewCss && d.kind == DictionaryKind.web
                            ? "${d.name} · ${chinese ? '右键调试 CSS' : 'Right-click to preview CSS'}"
                            : d.name,
                        child: Text(
                          d.name,
                          style: style.copyWith(
                            color: i == _tabs.index
                                ? Palette.of(context).accent
                                : Palette.of(context).ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      onTap: () => _tabs.animateTo(i),
                    ),
                  ),
              ],
            ),
          ),
          Tooltip(
            message: chinese
                ? "拖动调整宽度，双击自动适应"
                : "Drag to resize, double-click to fit",
            child: MouseRegion(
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
          tabs: [for (final d in widget.dictionaries) Tab(text: d.name)],
        ),
        Expanded(child: pages),
      ],
    );
  }

  Widget _result(
    BuildContext context,
    DictionaryEntry dictionary,
    bool active,
  ) {
    switch (dictionary.kind) {
      case DictionaryKind.web || DictionaryKind.chat:
        return WebDictionaryPage(word: widget.query, dictionary: dictionary);
      case DictionaryKind.api:
        return ApiResult(
          config: dictionary.web!.api!,
          word: widget.query,
          active: active,
        );
      case DictionaryKind.local:
        final files = dictionary.mdx;
        if (files == null) {
          return Center(child: Text(Strings.of(context).mdxInvalid));
        }
        return MdxResult(
          key: ObjectKey(files),
          word: widget.query,
          files: files,
          onLookup: widget.onLookup,
        );
    }
  }
}
