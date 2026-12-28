// One JSON document in the app's support folder, written whole and swapped
// in, so a crash never leaves half a file.
//
// On Android the lookup popup and the main app run side by side, each with
// its own copy in memory. [DocumentStore.reload] lets either one notice that
// the other has written the file since.

import "dart:convert";
import "dart:io";

import "package:dictbund/data/app_log.dart";

abstract interface class DocumentStore<T extends Object> {
  Future<T> load();
  Future<void> save(T value);

  /// What the file holds now if someone else changed it since this store last
  /// read or wrote it, else null.
  Future<T?> reload();
}

abstract class JsonFileStore<T extends Object> implements DocumentStore<T> {
  final File file;
  (DateTime, int)? _seen;

  JsonFileStore(this.file);

  T get empty;
  T decode(Map<String, dynamic> json);
  String encode(T value);

  Future<(DateTime, int)?> _stamp() async {
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) return null;
    return (stat.modified, stat.size);
  }

  Future<T> _read() async {
    final json = jsonDecode(utf8.decode(await file.readAsBytes())) as Map;
    return decode(json.cast<String, dynamic>());
  }

  @override
  Future<T> load() async {
    final stamp = await _stamp();
    if (stamp == null) return empty;
    try {
      final value = await _read();
      _seen = stamp;
      return value;
    } on FileSystemException {
      rethrow;
    } catch (err) {
      // Keep the unreadable file for inspection and start empty.
      AppLog.instance.error("store", "Unreadable ${file.path}", err);
      await file.rename("${file.path}.broken");
      return empty;
    }
  }

  @override
  Future<T?> reload() async {
    final stamp = await _stamp();
    if (stamp == null || stamp == _seen) return null;
    try {
      final value = await _read();
      _seen = stamp;
      return value;
    } catch (err) {
      AppLog.instance.error("store", "Could not reload ${file.path}", err);
      return null;
    }
  }

  @override
  Future<void> save(T value) async {
    await file.parent.create(recursive: true);
    final temporary = File("${file.path}.tmp");
    await temporary.writeAsString(encode(value), flush: true);
    await temporary.rename(file.path);
    _seen = await _stamp();
  }
}
