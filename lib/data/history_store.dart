// Atomic persistence for lookup history in history.json.

import "dart:convert";
import "dart:io";

import "package:dictbund/data/history.dart";
import "package:path/path.dart" as p;

abstract interface class HistoryStore {
  Future<LookupHistory> load();
  Future<void> save(LookupHistory history);
}

class FileHistoryStore implements HistoryStore {
  final File file;

  FileHistoryStore(this.file);

  factory FileHistoryStore.inDirectory(Directory directory) =>
      FileHistoryStore(File(p.join(directory.path, "history.json")));

  @override
  Future<LookupHistory> load() async {
    if (!await file.exists()) return LookupHistory.empty;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        return LookupHistory.fromJson(decoded.cast<String, dynamic>());
      }
      return LookupHistory.empty;
    } on FormatException {
      await file.rename("${file.path}.broken");
      return LookupHistory.empty;
    }
  }

  @override
  Future<void> save(LookupHistory history) async {
    await file.parent.create(recursive: true);
    final temporary = File("${file.path}.tmp");
    await temporary.writeAsString(history.encode(), flush: true);
    await temporary.rename(file.path);
  }
}

class MemoryHistoryStore implements HistoryStore {
  LookupHistory history;

  MemoryHistoryStore([this.history = LookupHistory.empty]);

  @override
  Future<LookupHistory> load() async => history;

  @override
  Future<void> save(LookupHistory history) async => this.history = history;
}
