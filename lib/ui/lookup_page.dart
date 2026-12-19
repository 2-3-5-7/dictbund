// The lookup page: a search box, the preset in use, and one tab for each
// dictionary of that preset.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/decor.dart";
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

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _lookup(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    final library = ref.read(libraryProvider);
    final language = ref.read(settingsProvider).studyLanguage;
    final preset = autoPresetFor(library, query, language);
    if (preset != null && preset != library.currentPresetId) {
      unawaited(
        ref
            .read(libraryProvider.notifier)
            .change((l) => l.selectPreset(preset)),
      );
    }
    ref.read(queryProvider.notifier).set(query);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final library = ref.watch(libraryProvider);
    final query = ref.watch(queryProvider);
    final Widget body;
    if (library.dictionaries.isEmpty) {
      body = EmptyState(
        title: s.noDictionariesTitle,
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
      body = EmptyState(title: s.lookupHintTitle, message: s.lookupHintMessage);
    } else {
      final dictionaries = library.lookupDictionaries;
      body = dictionaries.isEmpty
          ? EmptyState(
              title: s.presetEmptyTitle,
              message: s.presetEmptyMessage,
              ornament: false,
              actions: [
                OutlinedButton(
                  onPressed: () => ref.read(pageIndexProvider.notifier).set(2),
                  child: Text(s.openPresets),
                ),
              ],
            )
          : ResultTabs(
              key: ValueKey(dictionaries.map((d) => d.id).join(",")),
              query: query,
              dictionaries: dictionaries,
            );
    }
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey("searchField"),
                    controller: _controller,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _lookup,
                    decoration: InputDecoration(
                      hintText: s.searchHint,
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                      suffixIcon: IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .deleteButtonTooltip,
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _controller.clear();
                          _focus.requestFocus();
                        },
                      ),
                    ),
                  ),
                ),
                if (library.presets.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  const PresetPicker(),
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

/// Shows the preset in use and lets another be picked.
class PresetPicker extends ConsumerWidget {
  const PresetPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final library = ref.watch(libraryProvider);
    final current = library.currentPreset;
    return PopupMenuButton<String>(
      key: const ValueKey("presetPicker"),
      tooltip: s.presetLabel,
      initialValue: current?.id ?? "",
      onSelected: (id) => unawaited(
        ref
            .read(libraryProvider.notifier)
            .change((l) => l.selectPreset(id.isEmpty ? null : id)),
      ),
      itemBuilder: (context) => [
        PopupMenuItem(value: "", child: Text(s.allDictionaries)),
        for (final preset in library.presets)
          PopupMenuItem(value: preset.id, child: Text(preset.name)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                current?.name ?? s.allDictionaries,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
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

  const ResultTabs({
    super.key,
    required this.query,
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

  void _onTab() {
    if (_opened.add(_tabs.index) || _tabs.indexIsChanging) setState(() {});
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final language = ref.watch(settingsProvider.select((s) => s.studyLanguage));
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: [for (final d in widget.dictionaries) Tab(text: d.name)],
        ),
        Expanded(
          child: IndexedStack(
            index: _tabs.index,
            sizing: StackFit.expand,
            children: [
              for (final (i, d) in widget.dictionaries.indexed)
                _opened.contains(i)
                    ? KeyedSubtree(
                        key: ValueKey(d.id),
                        child: _result(context, d, dark, language),
                      )
                    : const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _result(
    BuildContext context,
    DictionaryEntry dictionary,
    bool dark,
    String language,
  ) {
    switch (dictionary.kind) {
      case DictionaryKind.web || DictionaryKind.chat:
        return WebDictionaryPage(
          word: widget.query,
          dictionary: dictionary,
          dark: dark,
          studyLanguage: language,
        );
      case DictionaryKind.api || DictionaryKind.local:
        return EmptyState(
          title: dictionary.name,
          message: Strings.of(context).notYet,
          ornament: false,
        );
    }
  }
}
