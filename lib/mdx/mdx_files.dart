import "dart:io";

import "package:dictbund/data/library.dart";
import "package:dict_reader/dict_reader.dart";
import "package:file_selector/file_selector.dart";
import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;

String normalizeDictionaryPath(String path) {
  final normalized = p.normalize(path.trim());
  return Platform.isWindows ? normalized.toLowerCase() : normalized;
}

/// The files of a local dictionary on this device.
class MdxFiles {
  final String path;
  final List<String> resources;
  const MdxFiles(this.path, [this.resources = const []]);
  Iterable<String> get paths => [path, ...resources];

  @override
  bool operator ==(Object other) =>
      other is MdxFiles &&
      other.path == path &&
      listEquals(other.resources, resources);

  @override
  int get hashCode => Object.hash(path, Object.hashAll(resources));
}

class DiscoveredMdx {
  /// Path inside the scanned folder, see [DictionaryEntry.mdx].
  final String path;
  final String suggestedName;

  const DiscoveredMdx({required this.path, required this.suggestedName});
}

/// Finds MDX files, and the MDD files that belong to them, in the folders
/// added on this device. The files are read where they are.
class MdxImporter {
  static Future<String?> pickFolder() => getDirectoryPath();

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

  /// Every readable `.mdx` file in [folders] and their subfolders, by name.
  /// Of two files with the same path inside their folders, the first counts.
  static Future<List<DiscoveredMdx>> scanFolders(List<String> folders) async {
    final seenFiles = <String>{};
    final seenPaths = <String>{};
    final discovered = <DiscoveredMdx>[];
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
        if (p.extension(entity.path).toLowerCase() != ".mdx") continue;
        if (!seenFiles.add(normalizeDictionaryPath(entity.path))) continue;
        final path = p.posix.joinAll(
          p.split(p.relative(entity.path, from: folder)),
        );
        if (seenPaths.contains(path.toLowerCase())) continue;
        try {
          final info = await _inspectHeader(entity);
          if (!info.isMdx) continue;
          seenPaths.add(path.toLowerCase());
          discovered.add(
            DiscoveredMdx(
              path: path,
              suggestedName: _cleanSuggestedName(entity.path, info.title),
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

  /// The files in [folders] behind each of [paths], see [DictionaryEntry.mdx].
  /// Those that are not on this device are left out.
  static Map<String, MdxFiles> locate(
    Iterable<String> paths,
    List<String> folders,
  ) {
    final listings = <String, List<String>>{};
    MdxFiles? find(String path) {
      final parts = p.posix.split(path);
      if (parts.contains("..")) return null;
      for (final folder in folders) {
        final dir = p.joinAll([folder, ...parts.take(parts.length - 1)]);
        final files = listings[dir] ??= _filesIn(dir);
        for (final file in files) {
          if (p.basename(file).toLowerCase() != parts.last.toLowerCase()) {
            continue;
          }
          return MdxFiles(
            file,
            _matchCompanionMdds(file, [
              for (final other in files)
                if (p.extension(other).toLowerCase() == ".mdd") other,
            ]),
          );
        }
      }
      return null;
    }

    return {for (final path in paths) path: ?find(path)};
  }

  static List<String> _filesIn(String folder) {
    try {
      return [
        for (final entity in Directory(folder).listSync())
          if (entity is File) entity.path,
      ];
    } on FileSystemException {
      return const [];
    }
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

  /// Adds the [discovered] dictionaries that [library] does not have yet. It
  /// removes none: a file missing here may well be on another device.
  static Library addDiscovered(
    Library library,
    List<DiscoveredMdx> discovered,
  ) {
    final seen = {for (final d in library.dictionaries) ?d.mdx?.toLowerCase()};
    var next = library;
    for (final item in discovered) {
      if (!seen.add(item.path.toLowerCase())) continue;
      next = next.addDictionary(
        DictionaryEntry(id: newId(), name: item.suggestedName, mdx: item.path),
      );
    }
    return next;
  }
}
