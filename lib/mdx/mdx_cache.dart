// Compact binary index cache (`.cidx`) for MDX/MDD dictionaries, stored in
// the app's own support directory so user dictionary folders stay completely
// untouched. Automatically invalidates when a dictionary file changes size or
// modification time.

import "dart:convert";
import "dart:io";

import "package:dict_reader/dict_reader.dart";
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";

class MdxCacheStats {
  final int count;
  final int bytes;
  const MdxCacheStats({required this.count, required this.bytes});
}

class MdxIndexCache {
  final Future<Directory> Function() _directoryProvider;

  MdxIndexCache({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? _defaultDirectory;

  factory MdxIndexCache.inDirectory(Directory dir) =>
      MdxIndexCache(directoryProvider: () async => dir);

  static final MdxIndexCache shared = MdxIndexCache();

  static Future<Directory> _defaultDirectory() async {
    final base = await getApplicationSupportDirectory();
    return Directory(p.join(base.path, "mdx_cache"));
  }

  /// Deterministic collision-resistant filename for any dictionary path.
  static String cacheFileName(String filePath) {
    final normalized = Platform.isWindows
        ? p.normalize(filePath).toLowerCase()
        : p.normalize(filePath);
    final bytes = utf8.encode(normalized);
    var h1 = 0x811c9dc5;
    var h2 = 0x050c5d1f;
    for (final b in bytes) {
      h1 = ((h1 ^ b) * 0x01000193) & 0xffffffff;
      h2 = ((h2 ^ (b + 17)) * 0x01000193) & 0xffffffff;
    }
    return "${h1.toRadixString(16).padLeft(8, "0")}${h2.toRadixString(16).padLeft(8, "0")}.cidx";
  }

  Future<File> cacheFileFor(String dictPath) async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, cacheFileName(dictPath)));
  }

  /// Opens [dictPath] using its `.cidx` cache if valid; otherwise scans the
  /// dictionary file and writes a fresh `.cidx` cache into app storage.
  Future<DictReader> openReader(String dictPath) async {
    final reader = DictReader(dictPath);
    try {
      final cacheFile = await cacheFileFor(dictPath);
      if (await cacheFile.exists()) {
        try {
          final bytes = await cacheFile.readAsBytes();
          await reader.importCidx(bytes);
          return reader;
        } catch (_) {
          // Stale, corrupt, or dictionary file changed — rebuild below.
          await reader.close();
        }
      }
      await reader.initDict();
      try {
        final cidx = await reader.exportCidx();
        await cacheFile.parent.create(recursive: true);
        final tmp = File("${cacheFile.path}.tmp");
        await tmp.writeAsBytes(cidx, flush: true);
        await tmp.rename(cacheFile.path);
      } catch (_) {
        // Caching is best-effort; lookup still succeeds with in-memory keys.
      }
      return reader;
    } catch (_) {
      await reader.close();
      rethrow;
    }
  }

  Future<MdxCacheStats> stats() async {
    final dir = await _directoryProvider();
    if (!await dir.exists()) {
      return const MdxCacheStats(count: 0, bytes: 0);
    }
    var count = 0;
    var bytes = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (p.extension(entity.path).toLowerCase() != ".cidx") continue;
      count++;
      try {
        bytes += await entity.length();
      } on FileSystemException {
        // Ignore raced deletion.
      }
    }
    return MdxCacheStats(count: count, bytes: bytes);
  }

  Future<void> clear() => keepOnly(const []);

  /// Deletes every index but those of the dictionary files [dictPaths].
  Future<void> keepOnly(Iterable<String> dictPaths) async {
    final keep = {for (final path in dictPaths) cacheFileName(path)};
    final dir = await _directoryProvider();
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      if (keep.contains(name)) continue;
      if (name.endsWith(".cidx") || name.endsWith(".cidx.tmp")) {
        try {
          await entity.delete();
        } on FileSystemException {
          // Ignore locked or already deleted cache files.
        }
      }
    }
  }
}
