// The app's own settings, kept apart from the library in settings.json, so
// a library shared or restored elsewhere never carries one device's look.

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

enum Appearance { system, light, dark }

class AppSettings {
  final Appearance appearance;

  /// The language being learned (`de`, `en`, …). Presets that switch by
  /// themselves only fit lookups in this language.
  final String studyLanguage;

  const AppSettings({
    this.appearance = Appearance.system,
    this.studyLanguage = "de",
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    appearance: Appearance.values.firstWhere(
      (a) => a.name == json["appearance"],
      orElse: () => Appearance.system,
    ),
    studyLanguage: json["studyLanguage"] as String? ?? "de",
  );

  Map<String, dynamic> toJson() => {
    "appearance": appearance.name,
    "studyLanguage": studyLanguage,
  };

  AppSettings copyWith({Appearance? appearance, String? studyLanguage}) =>
      AppSettings(
        appearance: appearance ?? this.appearance,
        studyLanguage: studyLanguage ?? this.studyLanguage,
      );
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
