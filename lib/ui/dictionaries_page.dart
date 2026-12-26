// Every dictionary, grouped by kind, with one Add button that lists every
// way to add one.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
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
      api.provider.isEmpty ? s.defaultService : api.provider,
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
    return Scaffold(
      appBar: AppBar(title: Text(s.dictionaries)),
      floatingActionButton: library.dictionaries.isEmpty
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey("addDictionary"),
              onPressed: () => unawaited(showAddDictionarySheet(context, ref)),
              icon: const Icon(Icons.add),
              label: Text(s.add),
            ),
      body: library.dictionaries.isEmpty
          ? EmptyState(
              title: s.noDictionariesTitle,
              message: s.noDictionariesMessage,
              actions: [
                FilledButton(
                  key: const ValueKey("dictionariesAddBuiltIns"),
                  onPressed: () => unawaited(addBuiltInsAndTell(context, ref)),
                  child: Text(s.addBuiltIns),
                ),
                OutlinedButton(
                  onPressed: () =>
                      unawaited(showAddDictionarySheet(context, ref)),
                  child: Text(s.addDictionary),
                ),
              ],
            )
          : _DictionaryList(library: library),
    );
  }
}

class _DictionaryList extends ConsumerWidget {
  final Library library;

  const _DictionaryList({required this.library});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final theme = Theme.of(context);
    final groups = [
      for (final kind in DictionaryKind.values)
        (
          kind,
          [
            for (final d in library.dictionaries)
              if (d.kind == kind) d,
          ],
        ),
    ].where((g) => g.$2.isNotEmpty);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            for (final (kind, dictionaries) in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Text(
                  kindName(s, kind),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: palette.inkSoft,
                  ),
                ),
              ),
              Card(
                child: Column(
                  children: [
                    for (final (i, d) in dictionaries.indexed) ...[
                      if (i > 0) const Divider(indent: 16, endIndent: 16),
                      ListTile(
                        title: Text(d.name),
                        subtitle: Text(d.enabled ? siteOf(d, s) : s.disabled),
                        onTap: () =>
                            unawaited(openDictionaryForm(context, existing: d)),
                        trailing: Switch(
                          value: d.enabled,
                          onChanged: (on) => unawaited(
                            ref
                                .read(libraryProvider.notifier)
                                .change(
                                  (l) => l.updateDictionary(
                                    d.copyWith(enabled: on),
                                  ),
                                ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
