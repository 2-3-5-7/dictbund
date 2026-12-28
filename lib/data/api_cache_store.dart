// Where the AI API answers are kept: api_cache.json.

import "dart:io";

import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/json_store.dart";
import "package:path/path.dart" as p;

abstract interface class ApiCacheStore implements DocumentStore<ApiCache> {}

class FileApiCacheStore extends JsonFileStore<ApiCache>
    implements ApiCacheStore {
  FileApiCacheStore(super.file);

  factory FileApiCacheStore.inDirectory(Directory directory) =>
      FileApiCacheStore(File(p.join(directory.path, "api_cache.json")));

  @override
  ApiCache get empty => ApiCache.empty;

  @override
  ApiCache decode(Map<String, dynamic> json) => ApiCache.fromJson(json);

  @override
  String encode(ApiCache value) => value.encode();
}

class MemoryApiCacheStore implements ApiCacheStore {
  ApiCache cache;

  MemoryApiCacheStore([this.cache = ApiCache.empty]);

  @override
  Future<ApiCache> load() async => cache;

  @override
  Future<ApiCache?> reload() async => null;

  @override
  Future<void> save(ApiCache value) async => cache = value;
}
