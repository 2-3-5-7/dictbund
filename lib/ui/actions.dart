// Actions shared by several pages: adding the built-in set, the "Add"
// sheet with every kind of dictionary.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/dictionary_form.dart";
import "package:dictbund/ui/strings.dart";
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
                  () => unawaited(
                    openDictionaryForm(context, kind: DictionaryKind.web),
                  ),
                ),
              ),
              ListTile(
                key: const ValueKey("sheetAddChat"),
                leading: const Icon(Icons.forum_outlined),
                title: Text(s.kindChat),
                subtitle: Text(s.kindChatHint),
                onTap: () => close(
                  () => unawaited(
                    openDictionaryForm(context, kind: DictionaryKind.chat),
                  ),
                ),
              ),
              for (final kind in [DictionaryKind.api, DictionaryKind.local])
                ListTile(
                  key: ValueKey(
                    kind == DictionaryKind.api
                        ? "sheetAddApi"
                        : "sheetAddLocal",
                  ),
                  leading: Icon(
                    kind == DictionaryKind.api
                        ? Icons.smart_toy_outlined
                        : Icons.folder_open_outlined,
                  ),
                  title: Text(
                    kind == DictionaryKind.api ? s.kindApi : s.kindLocal,
                  ),
                  subtitle: Text(
                    kind == DictionaryKind.api
                        ? s.kindApiHint
                        : s.kindLocalHint,
                  ),
                  onTap: () => close(
                    () => unawaited(openDictionaryForm(context, kind: kind)),
                  ),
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
  DictionaryKind kind = DictionaryKind.web,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        DictionaryForm(existing: existing, kind: existing?.kind ?? kind),
  ),
);
