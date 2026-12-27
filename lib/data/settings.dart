// The app's own settings, kept apart from the library in settings.json, so
// a library shared or restored elsewhere never carries one device's look.

import "dart:convert";
import "dart:io";

import "package:dictbund/web/preload_window.dart";
import "package:path/path.dart" as p;

const defaultSummonHotkey = "Alt+F1";
const defaultDesktopApiFontSize = 16;
const defaultMobileApiFontSize = 15;
const minApiFontSize = 12;
const maxApiFontSize = 24;
const desktopApiFontSizeStep = 2;
const mobileApiFontSizeStep = 1;

int? _normalizeApiFontSize(int? value) {
  if (value == null) return null;
  return value.clamp(minApiFontSize, maxApiFontSize);
}

class AppSettings {
  /// Null fits the current preset automatically.
  final double? dictionaryWidth;

  /// Maximum number of web dictionaries kept loaded concurrently.
  /// `null` uses the device default (8 on desktop, 3 on mobile); `0` means all.
  final int? webPreloadLimit;

  /// Windows-only: start WebView2 with `--remote-debugging-port=9222` on
  /// `127.0.0.1` so Chrome DevTools / AI tools can inspect live dictionary DOM.
  final bool webRemoteDebug;

  /// Windows-only: global hotkey to bring DictBund to front and focus search.
  /// Empty string disables the global summon hotkey.
  final String summonHotkey;

  /// Windows-only: press Ctrl+C twice quickly to look up clipboard text.
  final bool doubleCtrlCLookup;

  /// Windows-only: hold Alt and double-click a word to copy, restore clipboard,
  /// and look it up.
  final bool altDoubleClickLookup;

  /// Device-local directories recursively scanned for offline MDX/MDD files.
  final List<String> localDictionaryFolders;

  /// Device-local AI API result body font size in logical pixels (`12..24`,
  /// even integers). Null uses the device default (16 on desktop, 14 on mobile).
  final int? apiFontSize;

  const AppSettings({
    this.dictionaryWidth,
    this.webPreloadLimit,
    this.webRemoteDebug = false,
    this.summonHotkey = defaultSummonHotkey,
    this.doubleCtrlCLookup = true,
    this.altDoubleClickLookup = true,
    this.localDictionaryFolders = const [],
    this.apiFontSize,
  });

  int effectiveWebPreloadLimit({required bool mobile}) =>
      webPreloadLimit ??
      (mobile ? defaultMobileWebPreloadLimit : defaultDesktopWebPreloadLimit);

  int effectiveApiFontSize({required bool mobile}) =>
      apiFontSize ??
      (mobile ? defaultMobileApiFontSize : defaultDesktopApiFontSize);

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawLimit = (json["webPreloadLimit"] as num?)?.toInt();
    final rawApiFont = (json["apiFontSize"] as num?)?.toInt();
    return AppSettings(
      dictionaryWidth: (json["dictionaryWidth"] as num?)?.toDouble(),
      webPreloadLimit: rawLimit != null && rawLimit >= 0 ? rawLimit : null,
      webRemoteDebug: json["webRemoteDebug"] == true,
      summonHotkey: json.containsKey("summonHotkey")
          ? (json["summonHotkey"] as String? ?? "").trim()
          : defaultSummonHotkey,
      doubleCtrlCLookup: json["doubleCtrlCLookup"] as bool? ?? true,
      altDoubleClickLookup: json["altDoubleClickLookup"] as bool? ?? true,
      localDictionaryFolders: [
        for (final item in json["localDictionaryFolders"] as List? ?? const [])
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ],
      apiFontSize: _normalizeApiFontSize(rawApiFont),
    );
  }

  Map<String, dynamic> toJson() => {
    if (dictionaryWidth != null) "dictionaryWidth": dictionaryWidth,
    if (webPreloadLimit != null) "webPreloadLimit": webPreloadLimit,
    if (webRemoteDebug) "webRemoteDebug": true,
    if (summonHotkey != defaultSummonHotkey) "summonHotkey": summonHotkey,
    if (!doubleCtrlCLookup) "doubleCtrlCLookup": false,
    if (!altDoubleClickLookup) "altDoubleClickLookup": false,
    if (localDictionaryFolders.isNotEmpty)
      "localDictionaryFolders": localDictionaryFolders,
    if (apiFontSize != null) "apiFontSize": apiFontSize,
  };

  AppSettings copyWith({
    double? Function()? dictionaryWidth,
    int? Function()? webPreloadLimit,
    bool? webRemoteDebug,
    String? summonHotkey,
    bool? doubleCtrlCLookup,
    bool? altDoubleClickLookup,
    List<String>? localDictionaryFolders,
    int? Function()? apiFontSize,
  }) => AppSettings(
    dictionaryWidth: dictionaryWidth != null
        ? dictionaryWidth()
        : this.dictionaryWidth,
    webPreloadLimit: webPreloadLimit != null
        ? webPreloadLimit()
        : this.webPreloadLimit,
    webRemoteDebug: webRemoteDebug ?? this.webRemoteDebug,
    summonHotkey: summonHotkey ?? this.summonHotkey,
    doubleCtrlCLookup: doubleCtrlCLookup ?? this.doubleCtrlCLookup,
    altDoubleClickLookup: altDoubleClickLookup ?? this.altDoubleClickLookup,
    localDictionaryFolders:
        localDictionaryFolders ?? this.localDictionaryFolders,
    apiFontSize: apiFontSize != null ? apiFontSize() : this.apiFontSize,
  );

  AppSettings withLocalDictionaryFolders(List<String> folders) =>
      copyWith(localDictionaryFolders: List<String>.unmodifiable(folders));

  AppSettings withApiFontSize(int? size) =>
      copyWith(apiFontSize: () => _normalizeApiFontSize(size));

  AppSettings withDictionaryWidth(double? width) =>
      copyWith(dictionaryWidth: () => width);

  AppSettings withWebPreloadLimit(int? limit) => copyWith(
    webPreloadLimit: () => limit != null && limit >= 0 ? limit : null,
  );

  AppSettings withWebRemoteDebug(bool enabled) =>
      copyWith(webRemoteDebug: enabled);

  AppSettings withSummonHotkey(String hotkey) =>
      copyWith(summonHotkey: hotkey.trim());

  AppSettings withDoubleCtrlCLookup(bool enabled) =>
      copyWith(doubleCtrlCLookup: enabled);

  AppSettings withAltDoubleClickLookup(bool enabled) =>
      copyWith(altDoubleClickLookup: enabled);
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
