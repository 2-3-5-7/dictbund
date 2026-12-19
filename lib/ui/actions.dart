// Actions shared by several pages: adding the built-in set, the "Add"
// sheet with every kind of dictionary, and importing from Dictionariez.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/dictionary_form.dart";
import "package:dictbund/ui/strings.dart";
import "package:file_selector/file_selector.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

void tell(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> addBuiltInsAndTell(BuildContext context, WidgetRef ref) async {
  final s = Strings.of(context);
  final result = await ref.read(libraryProvider.notifier).addBuiltIns();
  if (!context.mounted) return;
  tell(
    context,
    result.addedDictionaries == 0 && result.addedPresets == 0
        ? s.builtInsAlreadyThere
        : s.builtInsAdded(result.addedDictionaries, result.addedPresets),
  );
}

/// Every way to add a dictionary, each with a line on what it is.
Future<void> showAddDictionarySheet(BuildContext context, WidgetRef ref) {
  final s = Strings.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      void close(void Function() then) {
        Navigator.of(sheet).pop();
        then();
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey("sheetAddBuiltIns"),
                leading: const Icon(Icons.auto_stories_outlined),
                title: Text(s.addBuiltIns),
                subtitle: Text(s.addBuiltInsHint),
                onTap: () =>
                    close(() => unawaited(addBuiltInsAndTell(context, ref))),
              ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                key: const ValueKey("sheetAddWeb"),
                leading: const Icon(Icons.public),
                title: Text(s.kindWeb),
                subtitle: Text(s.kindWebHint),
                onTap: () => close(
                  () => unawaited(openDictionaryForm(context, chat: false)),
                ),
              ),
              ListTile(
                key: const ValueKey("sheetAddChat"),
                leading: const Icon(Icons.forum_outlined),
                title: Text(s.kindChat),
                subtitle: Text(s.kindChatHint),
                onTap: () => close(
                  () => unawaited(openDictionaryForm(context, chat: true)),
                ),
              ),
              ListTile(
                key: const ValueKey("sheetImport"),
                leading: const Icon(Icons.file_download_outlined),
                title: Text(s.importDictionariez),
                subtitle: Text(s.importDictionariezHint),
                onTap: () =>
                    close(() => unawaited(showImportDialog(context, ref))),
              ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                enabled: false,
                leading: const Icon(Icons.smart_toy_outlined),
                title: Text(s.kindApi),
                subtitle: Text("${s.kindApiHint} · ${s.comingSoon}"),
              ),
              ListTile(
                enabled: false,
                leading: const Icon(Icons.folder_open_outlined),
                title: Text(s.kindLocal),
                subtitle: Text("${s.kindLocalHint} · ${s.comingSoon}"),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> openDictionaryForm(
  BuildContext context, {
  DictionaryEntry? existing,
  bool chat = false,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DictionaryForm(existing: existing, chat: chat),
  ),
);

/// Adds [imported] dictionaries whose names are not taken yet. Returns the
/// new library and how many were added.
({Library library, int added}) addImported(
  Library library,
  List<ImportedWebDictionary> imported,
) {
  final names = {for (final d in library.dictionaries) d.name};
  var next = library;
  var added = 0;
  for (final item in imported) {
    if (!names.add(item.name)) continue;
    next = next.addDictionary(
      DictionaryEntry(id: newId(), name: item.name, web: item.config),
    );
    added++;
  }
  return (library: next, added: added);
}

Future<void> showImportDialog(BuildContext context, WidgetRef ref) async {
  final s = Strings.of(context);
  final text = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(s.importTitle),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            TextField(
              key: const ValueKey("importText"),
              controller: text,
              minLines: 6,
              maxLines: 10,
              decoration: InputDecoration(hintText: s.importPasteHint),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.folder_open_outlined),
              label: Text(s.chooseFile),
              onPressed: () async {
                final file = await openFile(
                  acceptedTypeGroups: const [
                    XTypeGroup(label: "JSON", extensions: ["json", "txt"]),
                  ],
                );
                if (file != null) text.text = await file.readAsString();
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey("importConfirm"),
          onPressed: () => Navigator.of(dialog).pop(text.text),
          child: Text(s.importAction),
        ),
      ],
    ),
  );
  text.dispose();
  if (result == null || result.trim().isEmpty || !context.mounted) return;
  final WebDictionaryImportResult parsed;
  try {
    parsed = parseDictionariezJson(result);
  } on FormatException {
    tell(context, s.importFailed);
    return;
  }
  if (parsed.dictionaries.isEmpty) {
    tell(context, s.importNothing);
    return;
  }
  final added = addImported(ref.read(libraryProvider), parsed.dictionaries);
  await ref.read(libraryProvider.notifier).change((_) => added.library);
  if (!context.mounted) return;
  final skipped =
      parsed.dictionaries.length - added.added + parsed.skippedInvalid;
  tell(context, s.imported(added.added, skipped));
}
