// Actions shared by several pages: adding the built-in set, the "Add"
// sheet with every kind of dictionary, and scanning local MDX folders.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/platform/android_bridge.dart";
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

/// Scans [folders] for MDX/MDD dictionaries and incrementally reconciles them
/// into the user's [Library], preserving custom names, labels, enabled flags,
/// and preset memberships.
Future<LocalFolderSyncResult> refreshLocalFoldersAndTell(
  BuildContext context,
  WidgetRef ref,
  List<String> folders, {
  bool alreadyExisted = false,
}) async {
  final s = Strings.of(context);
  final discovered = await MdxImporter.scanFolders(folders);
  late LocalFolderSyncResult result;
  await ref.read(libraryProvider.notifier).change((library) {
    result = MdxImporter.syncToLibrary(
      library,
      discovered,
      scannedFolders: folders,
    );
    return result.library;
  });
  if (context.mounted) {
    final message = result.changed
        ? s.localFolderSynced(
            result.added,
            result.updated,
            result.removed,
            result.totalScanned,
          )
        : (alreadyExisted
              ? s.localFolderAlreadyAdded
              : s.localFolderUpToDate(result.totalScanned));
    tell(context, message);
  }
  return result;
}

/// Prompts for a local dictionary folder, saves it in device settings, and
/// immediately scans it for MDX/MDD files.
Future<void> addLocalFolderAndScan(
  BuildContext context,
  WidgetRef ref, {
  Future<String?> Function()? pickFolder,
}) async {
  if (!await AndroidBridge.instance.hasStoragePermission()) {
    if (!context.mounted) return;
    final s = Strings.of(context);
    final grant = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.storagePermissionTitle),
        content: Text(s.storagePermissionNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(s.storagePermissionGrant),
          ),
        ],
      ),
    );
    if (grant == true) {
      await AndroidBridge.instance.requestStoragePermission();
    }
    return;
  }
  final picked = await (pickFolder ?? MdxImporter.pickFolder)();
  if (picked == null || picked.trim().isEmpty || !context.mounted) return;
  final folder = picked.trim();
  final current = ref.read(settingsProvider).localDictionaryFolders;
  final norm = normalizeDictionaryPath(folder);
  final already = current.any((f) => normalizeDictionaryPath(f) == norm);
  if (!already) {
    await ref
        .read(settingsProvider.notifier)
        .change((st) => st.withLocalDictionaryFolders([...current, folder]));
  }
  if (!context.mounted) return;
  await refreshLocalFoldersAndTell(context, ref, [
    folder,
  ], alreadyExisted: already);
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
              ListTile(
                key: const ValueKey("sheetAddApi"),
                leading: const Icon(Icons.smart_toy_outlined),
                title: Text(s.kindApi),
                subtitle: Text(s.kindApiHint),
                onTap: () => close(
                  () => unawaited(
                    openDictionaryForm(context, kind: DictionaryKind.api),
                  ),
                ),
              ),
              ListTile(
                key: const ValueKey("sheetAddLocal"),
                leading: const Icon(Icons.folder_open_outlined),
                title: Text(s.addLocalFolder),
                subtitle: Text(s.kindLocalHint),
                onTap: () =>
                    close(() => unawaited(addLocalFolderAndScan(context, ref))),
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
