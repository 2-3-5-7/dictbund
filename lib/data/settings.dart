// The app's own settings, kept apart from the library in settings.json, so
// a library shared or restored elsewhere never carries one device's look.

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

class AppSettings {
  /// Null fits the current preset automatically.
  final double? dictionaryWidth;
  const AppSettings({this.dictionaryWidth});

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    dictionaryWidth: (json["dictionaryWidth"] as num?)?.toDouble(),
  );

  Map<String, dynamic> toJson() => {
    if (dictionaryWidth != null) "dictionaryWidth": dictionaryWidth,
  };

  AppSettings withDictionaryWidth(double? width) =>
      AppSettings(dictionaryWidth: width);
}

abstract interface class SettingsStore {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

class FileSettingsStore implements SettingsStore {
  final File file;

  FileSettingsStore(this.file);

  factory FileSettingsStore.inDirectory(Directory directory) =>
      FileSettingsStore(File(p.join(directory.path, "settings.json")));

  @override
  Future<AppSettings> load() async {
    if (!await file.exists()) return const AppSettings();
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is Map) return AppSettings.fromJson(json.cast());
    } on FormatException {
      // Fall through to the defaults.
    }
    return const AppSettings();
  }

  @override
  Future<void> save(AppSettings settings) async {
    await file.parent.create(recursive: true);
    final temporary = File("${file.path}.tmp");
    await temporary.writeAsString(jsonEncode(settings.toJson()), flush: true);
    await temporary.rename(file.path);
  }
}

class MemorySettingsStore implements SettingsStore {
  AppSettings settings;

  MemorySettingsStore([this.settings = const AppSettings()]);

  @override
  Future<AppSettings> load() async => settings;

  @override
  Future<void> save(AppSettings settings) async => this.settings = settings;
}
