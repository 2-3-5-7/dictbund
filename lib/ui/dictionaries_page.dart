// Every dictionary, grouped by kind, with one Add button that lists every
// way to add one. Local MDX dictionaries scan from configured folder paths
// and expose a single clean Refresh button on the "Local dictionary" header.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

String kindName(Strings s, DictionaryKind kind) => switch (kind) {
  DictionaryKind.web => s.kindWeb,
  DictionaryKind.chat => s.kindChat,
  DictionaryKind.api => s.kindApi,
  DictionaryKind.local => s.kindLocal,
};

/// The site a dictionary opens, for the line under its name.
String siteOf(DictionaryEntry dictionary, Strings s) {
  final web = dictionary.web;
  if (web == null) return p.basename(dictionary.mdx?.path ?? "");
  if (web.api case final api?) {
    return [
      aiProviderLabel(s, api.provider),
      api.model,
    ].where((v) => v.isNotEmpty).join(" · ");
  }
  final uri = Uri.tryParse(web.urlTemplate.replaceAll("<word>", "word"));
  return uri?.host.replaceFirst(RegExp(r"^www\."), "") ?? "";
}

bool _isInFolder(String filePath, String folderPath) {
  final file = normalizeDictionaryPath(filePath);
  final folder = normalizeDictionaryPath(folderPath);
  if (folder.isEmpty) return false;
  final prefix = folder.endsWith(p.separator)
      ? folder
      : "$folder${p.separator}";
  return file.startsWith(prefix);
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
      await refreshLocalFoldersAndTell(context, ref, widget.folders);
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

  Widget _tile(BuildContext context, Strings s, DictionaryEntry d) => ListTile(
    title: DictionaryTitle(name: d.name, label: d.label),
    subtitle: Text(
      d.enabled ? siteOf(d, s) : s.disabled,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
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

  Widget _gridGroup(
    BuildContext context,
    Strings s,
    List<DictionaryEntry> dictionaries,
  ) {
    final rows = <Widget>[];
    for (var i = 0; i < dictionaries.length; i += 2) {
      final left = dictionaries[i];
      final right = i + 1 < dictionaries.length ? dictionaries[i + 1] : null;
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Card(child: _tile(context, s, left))),
            const SizedBox(width: 12),
            Expanded(
              child: right == null
                  ? const SizedBox.shrink()
                  : Card(child: _tile(context, s, right)),
            ),
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _entriesBlock(
    BuildContext context,
    Strings s,
    List<DictionaryEntry> dictionaries,
    bool twoCol,
  ) {
    if (twoCol) return _gridGroup(context, s, dictionaries);
    return Card(
      child: Column(
        children: [
          for (final (i, d) in dictionaries.indexed) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            _tile(context, s, d),
          ],
        ],
      ),
    );
  }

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
    if (!showAdd && !showLocalTools) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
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
          if (showLocalTools) const SizedBox(width: 6),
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
        return ListView(
          padding: EdgeInsets.fromLTRB(
            widget.wide ? 24 : 16,
            widget.wide ? 16 : 4,
            widget.wide ? 24 : 16,
            widget.wide ? 24 : 96,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (gIndex, (kind, dictionaries))
                        in groups.indexed) ...[
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          4,
                          gIndex == 0 ? 4 : 22,
                          4,
                          10,
                        ),
                        child: SectionHeader(
                          title: kindName(s, kind),
                          count: dictionaries.length,
                          trailing: _sectionTrailing(context, s, kind, gIndex),
                        ),
                      ),
                      if (dictionaries.isEmpty && kind == DictionaryKind.local)
                        Card(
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
                        )
                      else
                        _entriesBlock(context, s, dictionaries, twoCol),
                    ],
                  ],
                ),
              ),
            ),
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
    final library = ref.read(libraryProvider);
    final folders = ref.read(settingsProvider).localDictionaryFolders;
    final affected = [
      for (final d in library.dictionaries)
        if (d.mdx != null && _isInFolder(d.mdx!.path, folder)) d,
    ];
    if (affected.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(s.localFolderRemoveQuestion(folder)),
          content: Text(s.localFolderRemoveNote),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(s.delete),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    final norm = normalizeDictionaryPath(folder);
    final nextFolders = [
      for (final f in folders)
        if (normalizeDictionaryPath(f) != norm) f,
    ];
    await ref
        .read(settingsProvider.notifier)
        .change((st) => st.withLocalDictionaryFolders(nextFolders));
    if (affected.isNotEmpty) {
      await ref.read(libraryProvider.notifier).change((lib) {
        var next = lib;
        for (final d in affected) {
          final covered = nextFolders.any(
            (other) => d.mdx != null && _isInFolder(d.mdx!.path, other),
          );
          if (!covered) next = next.removeDictionary(d.id);
        }
        return next;
      });
    }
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
