// Where the library is kept: library.json in the app's support folder.

import "dart:io";

import "package:dictbund/data/json_store.dart";
import "package:dictbund/data/library.dart";
import "package:path/path.dart" as p;

abstract interface class LibraryStore implements DocumentStore<Library> {}

class FileLibraryStore extends JsonFileStore<Library> implements LibraryStore {
  FileLibraryStore(super.file);

  factory FileLibraryStore.inDirectory(Directory directory) =>
      FileLibraryStore(File(p.join(directory.path, "library.json")));

  @override
  Library get empty => Library.empty;

  @override
  Library decode(Map<String, dynamic> json) => Library.fromJson(json);

  @override
  String encode(Library value) => value.encode();
}

class MemoryLibraryStore implements LibraryStore {
  Library library;

  MemoryLibraryStore([this.library = Library.empty]);

  @override
  Future<Library> load() async => library;

  @override
  Future<Library?> reload() async => null;

  @override
  Future<void> save(Library value) async => library = value;
}
