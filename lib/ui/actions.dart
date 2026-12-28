// Actions shared by several pages: snackbar notifications, the "Add"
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

/// Looks through this device's local folders and adds the dictionaries that
/// the library does not have yet.
Future<void> refreshLocalFoldersAndTell(
  BuildContext context,
  WidgetRef ref, {
  bool alreadyExisted = false,
}) async {
  // Without the permission Android shows the folders as empty.
  if (!await _ensureStoragePermission(context) || !context.mounted) return;
  final s = Strings.of(context);
  final discovered = await MdxImporter.scanFolders(
    ref.read(settingsProvider).localDictionaryFolders,
  );
  if (!context.mounted) return;
  var added = 0;
  await ref.read(libraryProvider.notifier).change((library) {
    final next = MdxImporter.addDiscovered(library, discovered);
    added = next.dictionaries.length - library.dictionaries.length;
    return next;
  });
  if (!context.mounted) return;
  ref.invalidate(localFilesProvider);
  final localFiles = ref.read(localFilesProvider);
  final missing = ref
      .read(libraryProvider)
      .dictionaries
      .where((d) => isMissingHere(d, localFiles))
      .length;
  final total = discovered.length;
  final message = added > 0
      ? s.localFolderSynced(added, total)
      : (alreadyExisted
            ? s.localFolderAlreadyAdded
            : s.localFolderUpToDate(total));
  tell(
    context,
    missing > 0 ? "$message${s.localMissingCount(missing)}" : message,
  );
}

/// Whether local files can be read now. If not, offers to open the system
/// page that grants it; the user then comes back and tries again.
Future<bool> _ensureStoragePermission(BuildContext context) async {
  if (await AndroidBridge.instance.hasStoragePermission()) return true;
  if (!context.mounted) return false;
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
  if (grant == true) await AndroidBridge.instance.requestStoragePermission();
  return false;
}

/// Prompts for a local dictionary folder, saves it in device settings, and
/// immediately scans it for MDX/MDD files.
Future<void> addLocalFolderAndScan(
  BuildContext context,
  WidgetRef ref, {
  Future<String?> Function()? pickFolder,
}) async {
  if (!await _ensureStoragePermission(context)) return;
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
  await refreshLocalFoldersAndTell(context, ref, alreadyExisted: already);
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
