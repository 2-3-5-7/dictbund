// Every dictionary, grouped by kind, with one Add button that lists every
// way to add one. Local MDX dictionaries scan from configured folder paths
// and expose a single clean Refresh button on the "Local dictionary" header.

import "dart:async";
import "dart:io";
import "dart:math" as math;

import "package:dictbund/data/ai_connection.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/mdx/mdx_cache.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/entry_actions.dart";
import "package:dictbund/ui/prompt_templates.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

String kindName(Strings s, DictionaryKind kind) => switch (kind) {
  DictionaryKind.web => s.kindWeb,
  DictionaryKind.chat => s.kindChat,
  DictionaryKind.api => s.kindApi,
  DictionaryKind.local => s.kindLocal,
};

/// What a dictionary asks, for the line under its name: a site, or an AI
/// service and model.
String siteOf(
  DictionaryEntry dictionary,
  List<AiConnection> services,
  Strings s,
) {
  final web = dictionary.web;
  if (web == null) return "";
  if (web.api case final api?) {
    return [
      aiProviderLabel(s, services, api.provider),
      api.model,
    ].where((v) => v.isNotEmpty).join(" · ");
  }
  final uri = Uri.tryParse(web.urlTemplate.replaceAll("<word>", "word"));
  return uri?.host.replaceFirst(RegExp(r"^www\."), "") ?? "";
}

class DictionariesPage extends ConsumerWidget {
  const DictionariesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final library = ref.watch(libraryProvider);
    final folders = ref.watch(
      settingsProvider.select((st) => st.localDictionaryFolders),
    );
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    final hasAny = library.dictionaries.isNotEmpty || folders.isNotEmpty;
    return Scaffold(
      appBar: wide ? null : AppBar(title: Text(s.dictionaries)),
      floatingActionButton: wide || !hasAny
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey("addDictionary"),
              onPressed: () => unawaited(showAddDictionarySheet(context, ref)),
              icon: const Icon(Icons.add),
              label: Text(s.add),
            ),
      body: !hasAny
          ? EmptyState(
              title: s.noDictionariesTitle,
              message: s.noDictionariesMessage,
              actions: [
                FilledButton(
                  key: const ValueKey("dictionariesOpenSync"),
                  onPressed: () => unawaited(openSyncPage(context)),
                  child: Text(s.importFromSync),
                ),
                OutlinedButton(
                  onPressed: () =>
                      unawaited(showAddDictionarySheet(context, ref)),
                  child: Text(s.addDictionary),
                ),
              ],
            )
          : _DictionaryList(library: library, folders: folders, wide: wide),
    );
  }
}

class _DictionaryList extends ConsumerStatefulWidget {
  final Library library;
  final List<String> folders;
  final bool wide;

  const _DictionaryList({
    required this.library,
    required this.folders,
    required this.wide,
  });

  @override
  ConsumerState<_DictionaryList> createState() => _DictionaryListState();
}

class _DictionaryListState extends ConsumerState<_DictionaryList> {
  bool _refreshingLocal = false;

  Future<void> _refreshAllLocalFolders() async {
    if (_refreshingLocal || widget.folders.isEmpty) return;
    setState(() => _refreshingLocal = true);
    try {
      await refreshLocalFoldersAndTell(context, ref);
    } finally {
      if (mounted) setState(() => _refreshingLocal = false);
    }
  }

  Future<void> _manageLocalFolders() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _LocalFoldersDialog(),
    );
  }

  void _move(String id, String target) => unawaited(
    ref
        .read(libraryProvider.notifier)
        .change((l) => l.moveDictionary(id, target)),
  );

  Widget _subtitle(Strings s, DictionaryEntry d) {
    if (d.mdx case final path?) {
      final missing = isMissingHere(d, ref.watch(localFilesProvider));
      return PathText(
        path,
        prefix: [
          if (!d.enabled) "${s.disabled} · ",
          if (missing) "${s.localMissing} · ",
        ].join(),
      );
    }
    return Text(
      d.enabled
          ? siteOf(d, ref.watch(libraryProvider).services, s)
          : s.disabled,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _tile(BuildContext context, Strings s, DictionaryEntry d) => ListTile(
    title: DictionaryTitle(name: d.name, label: d.label),
    subtitle: _subtitle(s, d),
    onTap: () => unawaited(openDictionaryForm(context, existing: d)),
    trailing: AppSwitch(
      value: d.enabled,
      onChanged: (on) => unawaited(
        ref
            .read(libraryProvider.notifier)
            .change((l) => l.updateDictionary(d.copyWith(enabled: on))),
      ),
    ),
  );

  Widget _grid(
    BuildContext context,
    Strings s,
    List<DictionaryEntry> dictionaries,
    double width,
  ) => ReorderableTwoColumns(
    ids: [for (final d in dictionaries) d.id],
    width: width,
    onReorder: (from, to) => _move(dictionaries[from].id, dictionaries[to].id),
    itemBuilder: (context, i) =>
        Card(child: _tile(context, s, dictionaries[i])),
  );

  Widget _list(
    BuildContext context,
    Strings s,
    List<DictionaryEntry> dictionaries,
  ) => SliverReorderableList(
    itemCount: dictionaries.length,
    onReorderItem: (from, to) =>
        _move(dictionaries[from].id, dictionaries[to].id),
    proxyDecorator: (child, _, _) => Material(
      elevation: 4,
      color: Palette.of(context).surface,
      borderRadius: BorderRadius.circular(12),
      child: child,
    ),
    itemBuilder: (context, i) => Material(
      key: ValueKey(dictionaries[i].id),
      color: Colors.transparent,
      child: Column(
        children: [
          if (i > 0) const Divider(indent: 16, endIndent: 16),
          DragToReorder(index: i, child: _tile(context, s, dictionaries[i])),
        ],
      ),
    ),
  );

  Widget? _sectionTrailing(
    BuildContext context,
    Strings s,
    DictionaryKind kind,
    int gIndex,
  ) {
    final palette = Palette.of(context);
    final showAdd = widget.wide && gIndex == 0;
    final showLocalTools =
        kind == DictionaryKind.local && widget.folders.isNotEmpty;
    final showAiTools =
        kind == DictionaryKind.chat || kind == DictionaryKind.api;
    if (!showAdd && !showLocalTools && !showAiTools) return null;
    Widget tool(String key, String tip, IconData icon, VoidCallback onTap) =>
        IconButton(
          key: ValueKey(key),
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: palette.inkSoft,
          onPressed: onTap,
          icon: Icon(icon),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (kind == DictionaryKind.api)
          tool(
            "apiServicesBtn",
            s.apiSettings,
            Icons.smart_toy_outlined,
            () => unawaited(openApiSettings(context)),
          ),
        if (showAiTools)
          tool(
            "promptTemplates_${kind.name}",
            s.prompt,
            Icons.text_snippet_outlined,
            () => unawaited(openPromptTemplates(context)),
          ),
        if (showLocalTools) ...[
          IconButton(
            key: const ValueKey("localRefreshBtn"),
            tooltip: s.localFolderRefresh,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            color: palette.inkSoft,
            onPressed: _refreshingLocal
                ? null
                : () => unawaited(_refreshAllLocalFolders()),
            icon: _refreshingLocal
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          IconButton(
            key: const ValueKey("localFoldersManageBtn"),
            tooltip: s.addLocalFolder,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            color: palette.inkSoft,
            onPressed: _refreshingLocal
                ? null
                : () => unawaited(_manageLocalFolders()),
            icon: const Icon(Icons.folder_outlined),
          ),
        ],
        if (showAdd) ...[
          if (showLocalTools || showAiTools) const SizedBox(width: 6),
          FilledButton.icon(
            key: const ValueKey("addDictionary"),
            onPressed: () => unawaited(showAddDictionarySheet(context, ref)),
            icon: const Icon(Icons.add, size: 17),
            label: Text(s.add),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final groups =
        [
              for (final kind in DictionaryKind.values)
                (
                  kind,
                  [
                    for (final d in widget.library.dictionaries)
                      if (d.kind == kind) d,
                  ],
                ),
            ]
            .where(
              (g) =>
                  g.$2.isNotEmpty ||
                  (g.$1 == DictionaryKind.local && widget.folders.isNotEmpty),
            )
            .toList();

    return LayoutBuilder(
      builder: (context, bounds) {
        final twoCol = bounds.maxWidth >= 820;
        final maxWidth = twoCol ? 1040.0 : 720.0;
        final edge = widget.wide ? 24.0 : 16.0;
        final side = math.max(edge, (bounds.maxWidth - maxWidth) / 2);
        Widget padded(Widget sliver, {double top = 0}) => SliverPadding(
          padding: EdgeInsets.fromLTRB(side, top, side, 0),
          sliver: sliver,
        );
        return CustomScrollView(
          slivers: [
            for (final (gIndex, (kind, dictionaries)) in groups.indexed) ...[
              padded(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                    child: SectionHeader(
                      title: kindName(s, kind),
                      count: dictionaries.length,
                      trailing: _sectionTrailing(context, s, kind, gIndex),
                    ),
                  ),
                ),
                top: gIndex > 0
                    ? (twoCol ? 22 - ReorderableTwoColumns.rowGap : 22)
                    : (widget.wide ? 20 : 8),
              ),
              if (dictionaries.isEmpty)
                padded(
                  SliverToBoxAdapter(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Text(
                          s.localFolderEmpty,
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkSoft,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else if (twoCol)
                SliverPadding(
                  padding: EdgeInsets.only(
                    left: side,
                    right: side - ReorderableTwoColumns.columnGap,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _grid(
                      context,
                      s,
                      dictionaries,
                      bounds.maxWidth - side * 2,
                    ),
                  ),
                )
              else
                padded(
                  DecoratedSliver(
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.line),
                    ),
                    sliver: _list(context, s, dictionaries),
                  ),
                ),
            ],
            SliverToBoxAdapter(child: SizedBox(height: widget.wide ? 24 : 96)),
          ],
        );
      },
    );
  }
}

class _LocalFoldersDialog extends ConsumerWidget {
  const _LocalFoldersDialog();

  Future<void> _removeFolder(
    BuildContext context,
    WidgetRef ref,
    String folder,
  ) async {
    final s = Strings.of(context);
    final folders = ref.read(settingsProvider).localDictionaryFolders;
    final norm = normalizeDictionaryPath(folder);
    final nextFolders = [
      for (final f in folders)
        if (normalizeDictionaryPath(f) != norm) f,
    ];
    ref.invalidate(localFilesProvider);
    final here = ref.read(localFilesProvider);
    final left = MdxImporter.locate(here.keys, nextFolders);
    final affected = {...here.keys}..removeAll(left.keys);
    var deleteEntries = false;
    if (affected.isNotEmpty) {
      final answer = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(s.localFolderRemoveQuestion(folder)),
          content: Text(s.localFolderRemoveNote),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text(s.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(s.localFolderRemoveAll),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(s.localFolderRemove),
            ),
          ],
        ),
      );
      if (answer == null || !context.mounted) return;
      deleteEntries = answer;
    }
    final libraryNotifier = ref.read(libraryProvider.notifier);
    await ref
        .read(settingsProvider.notifier)
        .change((st) => st.withLocalDictionaryFolders(nextFolders));
    // A folder that is away now, as on an unplugged drive, keeps its indexes.
    if (nextFolders.every((f) => Directory(f).existsSync())) {
      await MdxIndexCache.shared.keepOnly([
        for (final files in left.values) ...files.paths,
      ]);
    }
    if (!deleteEntries) return;
    await libraryNotifier.change((library) {
      var next = library;
      for (final d in library.dictionaries) {
        if (affected.contains(d.mdx)) next = next.removeDictionary(d.id);
      }
      return next;
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final folders = ref.watch(
      settingsProvider.select((st) => st.localDictionaryFolders),
    );
    return AlertDialog(
      title: Text(s.addLocalFolder),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, folder) in folders.indexed) ...[
              if (i > 0) const Divider(height: 1),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.folder_outlined,
                  size: 18,
                  color: palette.inkSoft,
                ),
                title: Text(
                  folder,
                  style: TextStyle(fontSize: 12, color: palette.ink),
                ),
                trailing: IconButton(
                  tooltip: s.localFolderRemove,
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () =>
                      unawaited(_removeFolder(context, ref, folder)),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => unawaited(addLocalFolderAndScan(context, ref)),
          icon: const Icon(Icons.add, size: 17),
          label: Text(s.add),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.save),
        ),
      ],
    );
  }
}
