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

  /// A local MDX file, with optional MDD resources.
  local,
}

String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, "0"),
  ).join();
}

class MdxFiles {
  final String path;
  final List<String> resources;
  const MdxFiles(this.path, [this.resources = const []]);
  Iterable<String> get paths => [path, ...resources];
  Map<String, dynamic> toJson() => {"path": path, "resources": resources};
  factory MdxFiles.fromJson(Map json) => MdxFiles(
    json["path"] as String,
    (json["resources"] as List? ?? const []).whereType<String>().toList(),
  );

  @override
  bool operator ==(Object other) {
    if (other is! MdxFiles ||
        other.path != path ||
        other.resources.length != resources.length) {
      return false;
    }
    for (var i = 0; i < resources.length; i++) {
      if (other.resources[i] != resources[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(path, Object.hashAll(resources));
}

class DictionaryEntry {
  final String id;
  final String name;

  /// Optional short disambiguation label (e.g. "德英", "英德", "词典").
  final String label;

  /// Shown in lookups. Off keeps it in the list but out of every tab.
  final bool enabled;

  /// Settings of a web, chat or API dictionary.
  final WebDictionaryConfig? web;
  final MdxFiles? mdx;

  const DictionaryEntry({
    required this.id,
    required this.name,
    this.label = "",
    this.enabled = true,
    this.web,
    this.mdx,
  }) : assert(web == null || mdx == null);

  String get fullName => label.isEmpty ? name : "$name · $label";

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
        label: (json["label"] as String? ?? "").trim(),
        enabled: json["enabled"] as bool? ?? true,
        mdx: json["web"] == null && json["mdx"] is Map
            ? MdxFiles.fromJson(json["mdx"] as Map)
            : null,
        web: json["web"] is Map
            ? WebDictionaryConfig.fromJson(
                (json["web"] as Map).cast<String, dynamic>(),
              )
            : null,
      );

  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    if (label.isNotEmpty) "label": label,
    if (!enabled) "enabled": false,
    if (web != null) "web": web!.toJson(),
    if (mdx != null) "mdx": mdx!.toJson(),
  };

  DictionaryEntry copyWith({
    String? name,
    String? label,
    bool? enabled,
    WebDictionaryConfig? web,
    MdxFiles? mdx,
  }) => DictionaryEntry(
    id: id,
    name: name ?? this.name,
    label: label ?? this.label,
    enabled: enabled ?? this.enabled,
    web: web ?? this.web,
    mdx: mdx ?? this.mdx,
  );
}

/// Which lookups a preset is for.
enum PresetTextKind {
  any,
  word,
  sentence;

  static PresetTextKind fromName(String? name) => PresetTextKind.values
      .firstWhere((kind) => kind.name == name, orElse: () => any);

  static PresetTextKind forText(String text) =>
      isWebDictionarySentence(text) ? sentence : word;
}

enum PresetDevice { any, mobile, desktop }

class PresetRule {
  final PresetDevice device;
  final PresetTextKind kind;

  /// Preset language code (`en`, `de`, …). Empty fits every language.
  final String language;

  const PresetRule({
    this.device = PresetDevice.any,
    this.kind = PresetTextKind.any,
    this.language = "",
  });

  factory PresetRule.fromJson(Map<String, dynamic> json) => PresetRule(
    device: PresetDevice.values.firstWhere(
      (d) => d.name == json["device"],
      orElse: () => PresetDevice.any,
    ),
    kind: PresetTextKind.fromName(json["kind"] as String?),
    language: json["language"] as String? ?? "",
  );

  Map<String, dynamic> toJson() => {
    "device": device.name,
    "kind": kind.name,
    "language": language,
  };

  bool fits(
    PresetTextKind input,
    Set<String> languages,
    PresetDevice platform,
  ) =>
      (device == PresetDevice.any || device == platform) &&
      (kind == PresetTextKind.any || kind == input) &&
      (language.isEmpty || languages.contains(language));

  @override
  bool operator ==(Object other) =>
      other is PresetRule &&
      other.device == device &&
      other.kind == kind &&
      other.language == language;

  @override
  int get hashCode => Object.hash(device, kind, language);
}

/// A set of dictionaries, in the order their tabs appear.
class Preset {
  final String id;
  final String name;
  final List<String> dictionaryIds;
  final PresetRule rule;
  final bool enabled;

  const Preset({
    required this.id,
    required this.name,
    this.dictionaryIds = const [],
    this.rule = const PresetRule(),
    this.enabled = true,
  });

  factory Preset.fromJson(Map<String, dynamic> json) => Preset(
    id: json["id"] as String,
    name: json["name"] as String? ?? "",
    dictionaryIds: [
      for (final id in json["dictionaries"] as List? ?? const []) "$id",
    ],
    enabled: json["enabled"] as bool? ?? true,
    rule: json["rule"] is Map
        ? PresetRule.fromJson((json["rule"] as Map).cast<String, dynamic>())
        : const PresetRule(),
  );

  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    "dictionaries": dictionaryIds,
    "enabled": enabled,
    "rule": rule.toJson(),
  };

  Preset copyWith({
    String? name,
    List<String>? dictionaryIds,
    PresetRule? rule,
    bool? enabled,
  }) => Preset(
    id: id,
    name: name ?? this.name,
    dictionaryIds: dictionaryIds ?? this.dictionaryIds,
    enabled: enabled ?? this.enabled,
    rule: rule ?? this.rule,
  );
}

/// Everything the user set up. Immutable: every change makes a new one.
class Library {
  static const formatVersion = 2;

  final List<DictionaryEntry> dictionaries;
  final List<Preset> presets;

  const Library({this.dictionaries = const [], this.presets = const []});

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

  /// List order is priority. The active choice belongs only to the lookup.
  List<Preset> matchingPresets(
    PresetTextKind input,
    Set<String> languages,
    PresetDevice device,
  ) => [
    for (final p in presets)
      if (p.enabled && p.rule.fits(input, languages, device)) p,
  ];

  List<DictionaryEntry> dictionariesFor(Preset preset) {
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
    return Library(dictionaries: dictionaries, presets: presets);
  }

  Map<String, dynamic> toJson() => {
    "format": "dictbund-library",
    "version": formatVersion,
    "dictionaries": [for (final d in dictionaries) d.toJson()],
    "presets": [for (final p in presets) p.toJson()],
  };

  String encode() => const JsonEncoder.withIndent(" ").convert(toJson());

  static Library decode(String text) =>
      Library.fromJson((jsonDecode(text) as Map).cast<String, dynamic>());

  Library copyWith({
    List<DictionaryEntry>? dictionaries,
    List<Preset>? presets,
  }) => Library(
    dictionaries: dictionaries ?? this.dictionaries,
    presets: presets ?? this.presets,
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
  );

  Library movePreset(int from, int to) {
    final next = [...presets];
    next.insert(to, next.removeAt(from));
    return copyWith(presets: next);
  }

  Library duplicatePreset(Preset source, String suffix) {
    var name = "${source.name} $suffix";
    var number = 2;
    while (presets.any((p) => p.name == name)) {
      name = "${source.name} $suffix ${number++}";
    }
    return addPreset(
      Preset(
        id: newId(),
        name: name,
        rule: source.rule,
        enabled: source.enabled,
        dictionaryIds: [...source.dictionaryIds],
      ),
    );
  }
}
