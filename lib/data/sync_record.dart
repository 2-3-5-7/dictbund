// What this device last had in common with GitHub, and the local libraries
// that pulls replaced: sync_record.json in the app's support folder.
//
// Comparing the library and GitHub with that common version tells which of
// the two has changed since.

import "dart:convert";
import "dart:io";

import "package:dictbund/data/json_store.dart";
import "package:dictbund/data/library.dart";
import "package:path/path.dart" as p;

/// The library as one commit on GitHub holds it.
class SyncVersion {
  final String repo;
  final String branch;
  final String sha;
  final String message;
  final DateTime date;
  final Library library;

  const SyncVersion({
    required this.repo,
    required this.branch,
    required this.sha,
    required this.message,
    required this.date,
    required this.library,
  });

  factory SyncVersion.fromJson(Map<String, dynamic> json) => SyncVersion(
    repo: json["repo"] as String,
    branch: json["branch"] as String,
    sha: json["sha"] as String,
    message: json["message"] as String? ?? "",
    date: DateTime.parse(json["date"] as String),
    library: Library.fromJson((json["library"] as Map).cast<String, dynamic>()),
  );

  Map<String, dynamic> toJson() => {
    "repo": repo,
    "branch": branch,
    "sha": sha,
    "message": message,
    "date": date.toUtc().toIso8601String(),
    "library": library.toJson(),
  };

  String get shortSha => sha.length > 7 ? sha.substring(0, 7) : sha;

  /// The device that pushed it, from the `[PC · name]` its message starts with.
  String get device =>
      RegExp(r"^\[([^\]]+)\]").firstMatch(message)?.group(1) ?? "";

  bool isIn(String repo, String branch) =>
      this.repo.toLowerCase() == repo.toLowerCase() && this.branch == branch;
}

class LibraryBackup {
  final DateTime savedAt;
  final Library library;

  const LibraryBackup({required this.savedAt, required this.library});

  factory LibraryBackup.fromJson(Map<String, dynamic> json) => LibraryBackup(
    savedAt: DateTime.parse(json["savedAt"] as String),
    library: Library.fromJson((json["library"] as Map).cast<String, dynamic>()),
  );

  Map<String, dynamic> toJson() => {
    "savedAt": savedAt.toUtc().toIso8601String(),
    "library": library.toJson(),
  };
}

class SyncRecord {
  static const maxBackups = 3;

  final SyncVersion? base;

  /// Newest first.
  final List<LibraryBackup> backups;

  const SyncRecord({this.base, this.backups = const []});

  static const empty = SyncRecord();

  factory SyncRecord.fromJson(Map<String, dynamic> json) => SyncRecord(
    base: json["base"] is Map
        ? SyncVersion.fromJson((json["base"] as Map).cast<String, dynamic>())
        : null,
    backups: [
      for (final item in json["backups"] as List? ?? const [])
        LibraryBackup.fromJson((item as Map).cast<String, dynamic>()),
    ],
  );

  Map<String, dynamic> toJson() => {
    if (base != null) "base": base!.toJson(),
    "backups": [for (final b in backups) b.toJson()],
  };

  SyncRecord withBase(SyncVersion? base) =>
      SyncRecord(base: base, backups: backups);

  SyncRecord withBackup(LibraryBackup backup) => SyncRecord(
    base: base,
    backups: [backup, ...backups].take(maxBackups).toList(),
  );
}

abstract interface class SyncRecordStore implements DocumentStore<SyncRecord> {}

class FileSyncRecordStore extends JsonFileStore<SyncRecord>
    implements SyncRecordStore {
  FileSyncRecordStore(super.file);

  factory FileSyncRecordStore.inDirectory(Directory directory) =>
      FileSyncRecordStore(File(p.join(directory.path, "sync_record.json")));

  @override
  SyncRecord get empty => SyncRecord.empty;

  @override
  SyncRecord decode(Map<String, dynamic> json) => SyncRecord.fromJson(json);

  @override
  String encode(SyncRecord value) => jsonEncode(value.toJson());
}

class MemorySyncRecordStore implements SyncRecordStore {
  SyncRecord record;

  MemorySyncRecordStore([this.record = SyncRecord.empty]);

  @override
  Future<SyncRecord> load() async => record;

  @override
  Future<SyncRecord?> reload() async => null;

  @override
  Future<void> save(SyncRecord value) async => record = value;
}
