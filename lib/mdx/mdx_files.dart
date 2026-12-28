import "dart:io";
import "dart:typed_data";

import "package:dictbund/data/library.dart";
import "package:dict_reader/dict_reader.dart";
import "package:file_selector/file_selector.dart";
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";

String normalizeDictionaryPath(String path) {
  final normalized = p.normalize(path.trim());
  return Platform.isWindows ? normalized.toLowerCase() : normalized;
}

bool isPathInsideFolder(String filePath, String folderPath) {
  final file = normalizeDictionaryPath(filePath);
  final folder = normalizeDictionaryPath(folderPath);
  if (folder.isEmpty) return false;
  final prefix = folder.endsWith(p.separator)
      ? folder
      : "$folder${p.separator}";
  return file.startsWith(prefix);
}

class DiscoveredMdx {
  final String path;
  final List<String> resources;
  final String suggestedName;

  const DiscoveredMdx({
    required this.path,
    required this.resources,
    required this.suggestedName,
  });
}

class LocalFolderSyncResult {
  final Library library;
  final int added;
  final int updated;
  final int removed;
  final int totalScanned;

  const LocalFolderSyncResult({
    required this.library,
    required this.added,
    required this.updated,
    required this.removed,
    required this.totalScanned,
  });

  bool get changed => added > 0 || updated > 0 || removed > 0;
}

/// Validates and opens MDX/MDD files in place on both PC and Android (no file
/// duplication). Also provides recursive folder scanning with automatic MDD
/// volume pairing.
class MdxImporter {
  static bool get mobile => Platform.isAndroid || Platform.isIOS;

  static Future<String?> pickFolder() => getDirectoryPath();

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

  static Future<Directory> _legacyFolder() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, "dictionaries"),
  );

  static Future<({bool isMdx, String title})> _inspectHeader(File file) async {
    final handle = await file.open();
    try {
      final len = await file.length();
      if (len < 8) throw const FormatException("File too short");
      final size = ByteData.sublistView(await handle.read(4)).getUint32(0);
      if (size < 2 || size + 8 > len) {
        throw const FormatException("Invalid MDX header length");
      }
    } finally {
      await handle.close();
    }
    final reader = DictReader(file.path);
    try {
      await reader.initDict(readKeys: false, readRecordBlockInfo: false);
      return (isMdx: reader.isMdx, title: reader.title.trim());
    } finally {
      await reader.close();
    }
  }

  static String _cleanSuggestedName(String path, String headerTitle) {
    final fallback = p.basenameWithoutExtension(path).trim();
    final title = headerTitle.replaceAll(RegExp(r"<[^>]+>"), "").trim();
    if (title.isEmpty ||
        title.length > 80 ||
        title.toLowerCase().contains("title (no html")) {
      return fallback;
    }
    return title;
  }

  /// Validates an MDX file and its optional MDD resources directly in place
  /// without copying large files.
  static Future<MdxFiles> prepare(MdxFiles selected, MdxFiles? previous) async {
    final paths = <String>[];
    for (final path in selected.paths) {
      if (previous?.paths.contains(path) ?? false) {
        paths.add(path);
        continue;
      }
      final file = File(path);
      final info = await _inspectHeader(file);
      if (info.isMdx != paths.isEmpty) {
        throw const FormatException("Expected MDX first, then MDD resources");
      }
      paths.add(file.path);
    }
    return MdxFiles(paths.first, paths.skip(1).toList());
  }

  /// Recursively scans [folders] for `.mdx` files and automatically pairs each
  /// with matching `.mdd` files (including multi-volume `.1.mdd`, `.2.mdd`,
  /// `_1.mdd` etc.) sitting in the same directory.
  static Future<List<DiscoveredMdx>> scanFolders(List<String> folders) async {
    final mdxByDir = <String, List<String>>{};
    final mddByDir = <String, List<String>>{};
    final seenPaths = <String>{};

    for (final rawFolder in folders) {
      final folder = rawFolder.trim();
      if (folder.isEmpty) continue;
      final dir = Directory(folder);
      if (!await dir.exists()) continue;
      // Pass over an unreadable subfolder and go on with the rest.
      final entities = dir
          .list(recursive: true, followLinks: false)
          .handleError((Object _) {}, test: (e) => e is FileSystemException);
      await for (final entity in entities) {
        if (entity is! File) continue;
        final ext = p.extension(entity.path).toLowerCase();
        if (ext != ".mdx" && ext != ".mdd") continue;
        final norm = normalizeDictionaryPath(entity.path);
        if (!seenPaths.add(norm)) continue;
        final parentKey = normalizeDictionaryPath(p.dirname(entity.path));
        if (ext == ".mdx") {
          (mdxByDir[parentKey] ??= []).add(entity.path);
        } else {
          (mddByDir[parentKey] ??= []).add(entity.path);
        }
      }
    }

    final discovered = <DiscoveredMdx>[];
    for (final entry in mdxByDir.entries) {
      final mdxPaths = entry.value..sort();
      final mddCandidates = (mddByDir[entry.key] ?? const <String>[])..sort();
      for (final mdxPath in mdxPaths) {
        try {
          final info = await _inspectHeader(File(mdxPath));
          if (!info.isMdx) continue;
          final resources = _matchCompanionMdds(mdxPath, mddCandidates);
          discovered.add(
            DiscoveredMdx(
              path: mdxPath,
              resources: resources,
              suggestedName: _cleanSuggestedName(mdxPath, info.title),
            ),
          );
        } catch (_) {
          // Skip invalid or unreadable .mdx files without aborting the scan.
        }
      }
    }
    discovered.sort(
      (a, b) => a.suggestedName.toLowerCase().compareTo(
        b.suggestedName.toLowerCase(),
      ),
    );
    return discovered;
  }

  static List<String> _matchCompanionMdds(
    String mdxPath,
    List<String> mddCandidates,
  ) {
    final stem = p.basenameWithoutExtension(mdxPath).toLowerCase();
    final matched = <String>[];
    for (final mddPath in mddCandidates) {
      final mddStem = p.basenameWithoutExtension(mddPath).toLowerCase();
      if (mddStem == stem) {
        matched.add(mddPath);
        continue;
      }
      if (mddStem.startsWith(stem) && mddStem.length > stem.length) {
        final suffix = mddStem.substring(stem.length);
        // Match multi-volume MDD patterns like `.1`, `.2`, `_1`, `-1`.
        if (RegExp(r"^[._-]\d+$").hasMatch(suffix)) {
          matched.add(mddPath);
        }
      }
    }
    matched.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return matched;
  }

  /// Incrementally reconciles [discovered] MDX files into [library]:
  /// - Existing local dictionaries keep their custom name, label, enabled flag,
  ///   and preset memberships, while refreshing their paired MDD list.
  /// - New MDX files are added cleanly.
  /// - Local dictionaries inside [scannedFolders] whose files were deleted are
  ///   removed automatically; entries outside [scannedFolders] are left intact.
  ///   So are those whose file is still there but could not be read, and those
  ///   in a folder that cannot be opened now (e.g. an unplugged drive).
  static LocalFolderSyncResult syncToLibrary(
    Library library,
    List<DiscoveredMdx> discovered, {
    required List<String> scannedFolders,
    String Function() id = newId,
  }) {
    var next = library;
    var added = 0;
    var updated = 0;
    var removed = 0;

    final existingByPath = <String, DictionaryEntry>{
      for (final d in library.dictionaries)
        if (d.mdx != null) normalizeDictionaryPath(d.mdx!.path): d,
    };
    final discoveredPaths = <String>{};

    for (final item in discovered) {
      final norm = normalizeDictionaryPath(item.path);
      discoveredPaths.add(norm);
      final files = MdxFiles(item.path, item.resources);
      final existing = existingByPath[norm];
      if (existing != null) {
        if (existing.mdx != files) {
          next = next.updateDictionary(existing.copyWith(mdx: files));
          updated++;
        }
      } else {
        next = next.addDictionary(
          DictionaryEntry(id: id(), name: item.suggestedName, mdx: files),
        );
        added++;
      }
    }

    final listable = <String, bool>{};
    bool canList(String folder) => listable[folder] ??= _canList(folder);

    for (final d in library.dictionaries) {
      final mdx = d.mdx;
      if (mdx == null) continue;
      final norm = normalizeDictionaryPath(mdx.path);
      if (discoveredPaths.contains(norm)) continue;
      final inScanned = scannedFolders.any(
        (folder) => isPathInsideFolder(mdx.path, folder) && canList(folder),
      );
      if (inScanned && !File(mdx.path).existsSync()) {
        next = next.removeDictionary(d.id);
        removed++;
      }
    }

    return LocalFolderSyncResult(
      library: next,
      added: added,
      updated: updated,
      removed: removed,
      totalScanned: discovered.length,
    );
  }

  static bool _canList(String folder) {
    try {
      Directory(folder).listSync(followLinks: false);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Cleans up legacy app-copied files if an older mobile build copied them.
  static Future<void> release(MdxFiles? old, Library current) async {
    if (!mobile || old == null) return;
    final folder = await _legacyFolder();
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
