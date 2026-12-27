// Where the library is kept: library.json in the app's support folder,
// written whole and swapped in, so a crash never leaves half a file.

import "dart:convert";
import "dart:io";

import "package:dictbund/data/builtin.dart";

import "package:dictbund/data/library.dart";
import "package:path/path.dart" as p;

abstract interface class LibraryStore {
  Future<Library> load();
  Future<void> save(Library library);
}

class FileLibraryStore implements LibraryStore {
  final File file;

  FileLibraryStore(this.file);

  factory FileLibraryStore.inDirectory(Directory directory) =>
      FileLibraryStore(File(p.join(directory.path, "library.json")));

  @override
  Future<Library> load() async {
    if (!await file.exists()) return Library.empty;
    try {
      final json = (jsonDecode(await file.readAsString()) as Map)
          .cast<String, dynamic>();
      final library = Library.fromJson(json);
      final withRules = json["version"] == 1
          ? upgradeBuiltinRules(library)
          : library;
      return upgradeBuiltinCss(withRules);
    } on FormatException {
      // Keep the unreadable file for inspection and start empty.
      await file.rename("${file.path}.broken");
      return Library.empty;
    }
  }

  @override
  Future<void> save(Library library) async {
    await file.parent.create(recursive: true);
    final temporary = File("${file.path}.tmp");
    await temporary.writeAsString(library.encode(), flush: true);
    await temporary.rename(file.path);
  }
}

class MemoryLibraryStore implements LibraryStore {
  Library library;

  MemoryLibraryStore([this.library = Library.empty]);

  @override
  Future<Library> load() async => library;

  @override
  Future<void> save(Library library) async => this.library = library;
}
