// Where the lookup history is kept: history.json.

import "dart:io";

import "package:dictbund/data/history.dart";
import "package:dictbund/data/json_store.dart";
import "package:path/path.dart" as p;

abstract interface class HistoryStore implements DocumentStore<LookupHistory> {}

class FileHistoryStore extends JsonFileStore<LookupHistory>
    implements HistoryStore {
  FileHistoryStore(super.file);

  factory FileHistoryStore.inDirectory(Directory directory) =>
      FileHistoryStore(File(p.join(directory.path, "history.json")));

  @override
  LookupHistory get empty => LookupHistory.empty;

  @override
  LookupHistory decode(Map<String, dynamic> json) =>
      LookupHistory.fromJson(json);

  @override
  String encode(LookupHistory value) => value.encode();
}

class MemoryHistoryStore implements HistoryStore {
  LookupHistory history;

  MemoryHistoryStore([this.history = LookupHistory.empty]);

  @override
  Future<LookupHistory> load() async => history;

  @override
  Future<LookupHistory?> reload() async => null;

  @override
  Future<void> save(LookupHistory value) async => history = value;
}
