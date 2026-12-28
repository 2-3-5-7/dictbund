// Plain JSON backup bundle for local export and overwrite import.
// Never contains AI API keys, GitHub tokens, or device-local settings.

import "dart:convert";

import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/history.dart";
import "package:dictbund/data/library.dart";

class BackupBundle {
  static const formatName = "dictbund-backup";
  static const formatVersion = 1;

  final Library library;
  final LookupHistory? history;
  final ApiCache? apiCache;
  final DateTime exportedAt;

  const BackupBundle({
    required this.library,
    this.history,
    this.apiCache,
    required this.exportedAt,
  });

  bool get hasHistory => history != null;
  bool get hasApiCache => apiCache != null;

  Map<String, dynamic> toJson() => {
    "format": formatName,
    "version": formatVersion,
    "exportedAt": exportedAt.toUtc().toIso8601String(),
    "library": library.toJson(),
    if (history != null) "history": history!.toJson(),
    if (apiCache != null) "apiCache": apiCache!.toJson(),
  };

  String encode() => const JsonEncoder.withIndent("  ").convert(toJson());

  /// Decodes either a full `dictbund-backup` bundle or a standalone
  /// `dictbund-library` (`library.json`) file. Throws [FormatException] on
  /// unrecognized or malformed JSON.
  static BackupBundle decode(String text) {
    try {
      return _decode(text);
    } on FormatException {
      rethrow;
    } catch (err) {
      throw FormatException("Malformed backup: $err");
    }
  }

  static BackupBundle _decode(String text) {
    final decoded = jsonDecode(text.trim());
    if (decoded is! Map) {
      throw const FormatException("Expected a JSON object");
    }
    final map = decoded.cast<String, dynamic>();
    final format = map["format"] as String?;
    if (format == formatName) {
      final libJson = map["library"];
      if (libJson is! Map) {
        throw const FormatException("Missing library object");
      }
      final historyJson = map["history"];
      final cacheJson = map["apiCache"];
      return BackupBundle(
        library: Library.fromJson(libJson.cast<String, dynamic>()),
        history: historyJson is Map
            ? LookupHistory.fromJson(historyJson.cast<String, dynamic>())
            : null,
        apiCache: cacheJson is Map
            ? ApiCache.fromJson(cacheJson.cast<String, dynamic>())
            : null,
        exportedAt:
            DateTime.tryParse(map["exportedAt"] as String? ?? "")?.toUtc() ??
            DateTime.now().toUtc(),
      );
    }
    if (format == "dictbund-library" ||
        (map["dictionaries"] is List && map["presets"] is List)) {
      return BackupBundle(
        library: Library.fromJson(map),
        exportedAt: DateTime.now().toUtc(),
      );
    }
    throw const FormatException("Unrecognized backup file format");
  }
}
