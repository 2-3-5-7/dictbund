// Atomic persistence for AI API response cache in api_cache.json.

import "dart:convert";
import "dart:io";

import "package:dictbund/data/api_cache.dart";
import "package:path/path.dart" as p;

abstract interface class ApiCacheStore {
  Future<ApiCache> load();
  Future<void> save(ApiCache cache);
}

class FileApiCacheStore implements ApiCacheStore {
  final File file;

  FileApiCacheStore(this.file);

  factory FileApiCacheStore.inDirectory(Directory directory) =>
      FileApiCacheStore(File(p.join(directory.path, "api_cache.json")));

  @override
  Future<ApiCache> load() async {
    if (!await file.exists()) return ApiCache.empty;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        return ApiCache.fromJson(decoded.cast<String, dynamic>());
      }
      return ApiCache.empty;
    } on FormatException {
      await file.rename("${file.path}.broken");
      return ApiCache.empty;
    }
  }

  @override
  Future<void> save(ApiCache cache) async {
    await file.parent.create(recursive: true);
    final temporary = File("${file.path}.tmp");
    await temporary.writeAsString(cache.encode(), flush: true);
    await temporary.rename(file.path);
  }
}

class MemoryApiCacheStore implements ApiCacheStore {
  ApiCache cache;

  MemoryApiCacheStore([this.cache = ApiCache.empty]);

  @override
  Future<ApiCache> load() async => cache;

  @override
  Future<void> save(ApiCache cache) async => this.cache = cache;
}
