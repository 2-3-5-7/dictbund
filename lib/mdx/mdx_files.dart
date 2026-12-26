import "dart:io";
import "dart:typed_data";

import "package:dictbund/data/library.dart";
import "package:dict_reader/dict_reader.dart";
import "package:file_selector/file_selector.dart";
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";

/// Desktop dictionaries stay in place. Phone file pickers may return temporary
/// copies, so only new selections are streamed to an app-owned file.
class MdxImporter {
  static bool get mobile => Platform.isAndroid || Platform.isIOS;
  static Future<List<XFile>> pick({bool resources = false}) => openFiles(
    acceptedTypeGroups: mobile
        ? const []
        : [
            XTypeGroup(
              label: resources ? "MDD" : "MDX / MDD",
              extensions: resources ? ["mdd"] : ["mdx", "mdd"],
            ),
          ],
  );
  static Future<Directory> _folder() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, "dictionaries"),
  );

  static Future<MdxFiles> prepare(MdxFiles selected, MdxFiles? previous) async {
    final created = <File>[];
    try {
      final paths = <String>[];
      for (final path in selected.paths) {
        if (previous?.paths.contains(path) ?? false) {
          paths.add(path);
          continue;
        }
        var file = File(path);
        if (mobile) {
          final folder = await _folder();
          await folder.create(recursive: true);
          final copy = File(
            p.join(folder.path, newId() + p.extension(path).toLowerCase()),
          );
          created.add(copy);
          file = await file.copy(copy.path);
        }
        // Check the declared header length before asking the reader to allocate it.
        final handle = await file.open();
        try {
          final size = ByteData.sublistView(await handle.read(4)).getUint32(0);
          if (size < 2 || size + 8 > await handle.length()) {
            throw const FormatException();
          }
        } finally {
          await handle.close();
        }
        final reader = DictReader(file.path);
        try {
          await reader.initDict(readKeys: false, readRecordBlockInfo: false);
          if (reader.isMdx != (paths.isEmpty)) throw const FormatException();
        } finally {
          await reader.close();
        }
        paths.add(file.path);
      }
      return MdxFiles(paths.first, paths.skip(1).toList());
    } catch (_) {
      for (final file in created) {
        if (await file.exists()) await file.delete();
      }
      rethrow;
    }
  }

  static Future<void> release(MdxFiles? old, Library current) async {
    if (!mobile || old == null) return;
    final folder = await _folder();
    for (final path in old.paths) {
      if (!p.equals(p.dirname(path), folder.path) ||
          !RegExp(r"^[a-f0-9]{32}\.md[dx]$").hasMatch(p.basename(path))) {
        continue;
      }
      if (current.dictionaries.any(
        (d) => d.mdx?.paths.contains(path) ?? false,
      )) {
        continue;
      }
      try {
        await File(path).delete();
      } on FileSystemException {
        /* already gone or still in use */
      }
    }
  }
}
