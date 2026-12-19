// The user's dictionaries and presets, kept as one JSON document.
//
// Ids are random strings made when an entry is created and never change,
// so the same library means the same thing on every device and a backup
// or a cloud copy is just this document.

import "dart:convert";
import "dart:math";

import "package:dictbund/data/web_config.dart";

/// What kind of dictionary an entry is.
enum DictionaryKind {
  /// A dictionary page opened at an address with the word in it.
  web,

  /// An AI site whose input box gets the prompt.
  chat,

  /// An AI service asked through its API.
  api,

  /// A local MDX file (step 3).
  local,
}

String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, "0"),
  ).join();
}

class DictionaryEntry {
  final String id;
  final String name;

  /// Shown in lookups. Off keeps it in the list but out of every tab.
  final bool enabled;

  /// Settings of a web, chat or API dictionary.
  final WebDictionaryConfig? web;

  const DictionaryEntry({
    required this.id,
    required this.name,
    this.enabled = true,
    this.web,
  });

  DictionaryKind get kind {
    final web = this.web;
    if (web == null) return DictionaryKind.local;
    if (web.isApi) return DictionaryKind.api;
    if (web.isChat) return DictionaryKind.chat;
    return DictionaryKind.web;
  }

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) =>
      DictionaryEntry(
        id: json["id"] as String,
        name: json["name"] as String? ?? "",
        enabled: json["enabled"] as bool? ?? true,
        web: json["web"] is Map
            ? WebDictionaryConfig.fromJson(
                (json["web"] as Map).cast<String, dynamic>(),
              )
            : null,
      );

  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    if (!enabled) "enabled": false,
    if (web != null) "web": web!.toJson(),
  };

  DictionaryEntry copyWith({
    String? name,
    bool? enabled,
    WebDictionaryConfig? web,
  }) => DictionaryEntry(
    id: id,
    name: name ?? this.name,
    enabled: enabled ?? this.enabled,
    web: web ?? this.web,
  );
}

/// Which lookups a preset is for.
enum PresetTextKind {
  any,
  word,
  sentence;

  static PresetTextKind fromName(String? name) => PresetTextKind.values
      .firstWhere((kind) => kind.name == name, orElse: () => any);

  bool fits(String text) => switch (this) {
    any => true,
    word => !isWebDictionarySentence(text),
    sentence => isWebDictionarySentence(text),
  };
}

/// When a preset is picked automatically (step 2).
class PresetRule {
  final bool auto;
  final PresetTextKind kind;

  /// Study language code (`en`, `de`, …). Empty fits every language.
  final String language;

  const PresetRule({
    this.auto = false,
    this.kind = PresetTextKind.any,
    this.language = "",
  });

  factory PresetRule.fromJson(Map<String, dynamic> json) => PresetRule(
    auto: json["auto"] as bool? ?? false,
    kind: PresetTextKind.fromName(json["kind"] as String?),
    language: json["language"] as String? ?? "",
  );

  Map<String, dynamic> toJson() => {
    "auto": auto,
    "kind": kind.name,
    "language": language,
  };

  bool fits(String text, String studyLanguage) =>
      auto &&
      kind.fits(text) &&
      (language.isEmpty || language == studyLanguage);

  @override
  bool operator ==(Object other) =>
      other is PresetRule &&
      other.auto == auto &&
      other.kind == kind &&
      other.language == language;

  @override
  int get hashCode => Object.hash(auto, kind, language);
}

/// A set of dictionaries, in the order their tabs appear.
class Preset {
  final String id;
  final String name;
  final List<String> dictionaryIds;
  final PresetRule rule;

  const Preset({
    required this.id,
    required this.name,
    this.dictionaryIds = const [],
    this.rule = const PresetRule(),
  });

  factory Preset.fromJson(Map<String, dynamic> json) => Preset(
    id: json["id"] as String,
    name: json["name"] as String? ?? "",
    dictionaryIds: [
      for (final id in json["dictionaries"] as List? ?? const []) "$id",
    ],
    rule: json["rule"] is Map
        ? PresetRule.fromJson((json["rule"] as Map).cast<String, dynamic>())
        : const PresetRule(),
  );

  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    "dictionaries": dictionaryIds,
    "rule": rule.toJson(),
  };

  Preset copyWith({
    String? name,
    List<String>? dictionaryIds,
    PresetRule? rule,
  }) => Preset(
    id: id,
    name: name ?? this.name,
    dictionaryIds: dictionaryIds ?? this.dictionaryIds,
    rule: rule ?? this.rule,
  );
}

/// Everything the user set up. Immutable: every change makes a new one.
class Library {
  static const formatVersion = 1;

  final List<DictionaryEntry> dictionaries;
  final List<Preset> presets;

  /// The preset in use. Null shows every enabled dictionary.
  final String? currentPresetId;

  const Library({
    this.dictionaries = const [],
    this.presets = const [],
    this.currentPresetId,
  });

  static const empty = Library();

  DictionaryEntry? dictionary(String id) {
    for (final entry in dictionaries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  Preset? preset(String id) {
    for (final preset in presets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  Preset? get currentPreset =>
      currentPresetId == null ? null : preset(currentPresetId!);

  /// The tabs to show: the current preset's enabled dictionaries in its
  /// order, or every enabled dictionary when no preset is in use.
  List<DictionaryEntry> get lookupDictionaries {
    final preset = currentPreset;
    if (preset == null) {
      return [
        for (final d in dictionaries)
          if (d.enabled) d,
      ];
    }
    return [
      for (final id in preset.dictionaryIds)
        if (dictionary(id) case final d? when d.enabled) d,
    ];
  }

  factory Library.fromJson(Map<String, dynamic> json) {
    final dictionaries = [
      for (final item in json["dictionaries"] as List? ?? const [])
        if (item is Map && item["id"] is String)
          DictionaryEntry.fromJson(item.cast<String, dynamic>()),
    ];
    final presets = [
      for (final item in json["presets"] as List? ?? const [])
        if (item is Map && item["id"] is String)
          Preset.fromJson(item.cast<String, dynamic>()),
    ];
    final current = json["currentPreset"] as String?;
    return Library(
      dictionaries: dictionaries,
      presets: presets,
      currentPresetId: presets.any((p) => p.id == current) ? current : null,
    );
  }

  Map<String, dynamic> toJson() => {
    "format": "dictbund-library",
    "version": formatVersion,
    "dictionaries": [for (final d in dictionaries) d.toJson()],
    "presets": [for (final p in presets) p.toJson()],
    if (currentPresetId != null) "currentPreset": currentPresetId,
  };

  String encode() => const JsonEncoder.withIndent(" ").convert(toJson());

  static Library decode(String text) =>
      Library.fromJson((jsonDecode(text) as Map).cast<String, dynamic>());

  Library copyWith({
    List<DictionaryEntry>? dictionaries,
    List<Preset>? presets,
    String? Function()? currentPresetId,
  }) => Library(
    dictionaries: dictionaries ?? this.dictionaries,
    presets: presets ?? this.presets,
    currentPresetId: currentPresetId != null
        ? currentPresetId()
        : this.currentPresetId,
  );

  // Changes. Each returns a new library.

  Library addDictionary(DictionaryEntry entry) =>
      copyWith(dictionaries: [...dictionaries, entry]);

  Library updateDictionary(DictionaryEntry entry) => copyWith(
    dictionaries: [for (final d in dictionaries) d.id == entry.id ? entry : d],
  );

  /// Removes the dictionary and takes it out of every preset.
  Library removeDictionary(String id) => copyWith(
    dictionaries: [
      for (final d in dictionaries)
        if (d.id != id) d,
    ],
    presets: [
      for (final p in presets)
        p.copyWith(
          dictionaryIds: [
            for (final d in p.dictionaryIds)
              if (d != id) d,
          ],
        ),
    ],
  );

  Library moveDictionary(int from, int to) {
    final list = [...dictionaries];
    final item = list.removeAt(from);
    list.insert(to > from ? to - 1 : to, item);
    return copyWith(dictionaries: list);
  }

  Library addPreset(Preset preset) => copyWith(presets: [...presets, preset]);

  Library updatePreset(Preset preset) => copyWith(
    presets: [for (final p in presets) p.id == preset.id ? preset : p],
  );

  Library removePreset(String id) => copyWith(
    presets: [
      for (final p in presets)
        if (p.id != id) p,
    ],
    currentPresetId: () => currentPresetId == id ? null : currentPresetId,
  );

  Library selectPreset(String? id) => copyWith(
    currentPresetId: () => id != null && preset(id) == null ? null : id,
  );
}
