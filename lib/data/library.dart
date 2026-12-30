// The user's dictionaries and presets, kept as one JSON document.
//
// Ids are random strings made when an entry is created and never change,
// so the same library means the same thing on every device and a backup
// or a cloud copy is just this document.

import "dart:convert";
import "dart:math";

import "package:dictbund/data/ai_connection.dart";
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

class DictionaryEntry {
  final String id;
  final String name;

  /// Optional short disambiguation label (e.g. "德英", "英德", "词典").
  final String label;

  /// Shown in lookups. Off keeps it in the list but out of every tab.
  final bool enabled;

  /// Settings of a web, chat or API dictionary.
  final WebDictionaryConfig? web;

  /// Where a local dictionary is inside the folder added on each device, as
  /// in "Oxford/oed.mdx". It identifies the dictionary across devices.
  final String? mdx;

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
        mdx: json["web"] == null ? json["mdx"] as String? : null,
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
    if (mdx != null) "mdx": mdx,
  };

  DictionaryEntry copyWith({
    String? name,
    String? label,
    bool? enabled,
    WebDictionaryConfig? web,
  }) => DictionaryEntry(
    id: id,
    name: name ?? this.name,
    label: label ?? this.label,
    enabled: enabled ?? this.enabled,
    web: web ?? this.web,
    mdx: mdx,
  );
}

/// Which lookups a preset is for.
enum PresetTextKind {
  word,
  sentence;

  static PresetTextKind? fromName(String? name) =>
      PresetTextKind.values.where((kind) => kind.name == name).firstOrNull;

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
    this.kind = PresetTextKind.word,
    this.language = "",
  });

  factory PresetRule.fromJson(Map<String, dynamic> json) => PresetRule(
    device: PresetDevice.values.firstWhere(
      (d) => d.name == json["device"],
      orElse: () => PresetDevice.any,
    ),
    kind:
        PresetTextKind.fromName(json["kind"] as String?) ?? PresetTextKind.word,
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
      kind == input &&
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
  static const formatVersion = 3;

  final List<DictionaryEntry> dictionaries;
  final List<Preset> presets;

  /// The AI services API dictionaries can use, without address or key.
  final List<AiConnection> services;

  /// The questions the AI dictionaries choose from.
  final List<PromptTemplate> prompts;

  const Library({
    this.dictionaries = const [],
    this.presets = const [],
    this.services = AiConnection.defaults,
    this.prompts = const [],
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

  AiConnection? service(String id) => AiConnection.find(services, id);

  PromptTemplate? prompt(String id) =>
      prompts.where((p) => p.id == id).firstOrNull;

  /// What the AI dictionary [entry] asks about [text].
  String questionOf(DictionaryEntry entry, String text) =>
      (prompt(entry.web?.prompt ?? "") ?? const PromptTemplate(id: "")).fill(
        text,
      );

  /// The dictionaries that ask with the prompt template [id].
  List<DictionaryEntry> dictionariesAsking(String id) => [
    for (final d in dictionaries)
      if (d.web?.prompt == id) d,
  ];

  /// What a new API dictionary starts with.
  String get defaultServiceId =>
      (service(AiService.openrouter.name) ?? services.firstOrNull)?.id ?? "";

  /// The dictionaries that ask the service [id].
  List<DictionaryEntry> dictionariesUsing(String id) => [
    for (final d in dictionaries)
      if (d.web?.api?.provider.trim().toLowerCase() == id) d,
  ];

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
    return Library(
      dictionaries: dictionaries,
      presets: presets,
      services: AiConnection.listFromJson(json["services"]),
      prompts: [
        for (final item in json["prompts"] as List? ?? const [])
          if (item is Map && item["id"] is String)
            PromptTemplate.fromJson(item.cast<String, dynamic>()),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    "format": "dictbund-library",
    "version": formatVersion,
    "dictionaries": [for (final d in dictionaries) d.toJson()],
    "presets": [for (final p in presets) p.toJson()],
    if (!AiConnection.isDefaultList(services))
      "services": [for (final s in services) s.toJson()],
    if (prompts.isNotEmpty) "prompts": [for (final p in prompts) p.toJson()],
  };

  String encode() => const JsonEncoder.withIndent(" ").convert(toJson());

  static Library decode(String text) =>
      Library.fromJson((jsonDecode(text) as Map).cast<String, dynamic>());

  Library copyWith({
    List<DictionaryEntry>? dictionaries,
    List<Preset>? presets,
    List<AiConnection>? services,
    List<PromptTemplate>? prompts,
  }) => Library(
    dictionaries: dictionaries ?? this.dictionaries,
    presets: presets ?? this.presets,
    services: services ?? this.services,
    prompts: prompts ?? this.prompts,
  );

  // Changes. Each returns a new library.

  Library addDictionary(DictionaryEntry entry) =>
      copyWith(dictionaries: [...dictionaries, entry]);

  Library updateDictionary(DictionaryEntry entry) => copyWith(
    dictionaries: [for (final d in dictionaries) d.id == entry.id ? entry : d],
  );

  /// Every dictionary in the order the dictionary list shows: by kind.
  List<DictionaryEntry> get listedDictionaries => [
    for (final kind in DictionaryKind.values)
      for (final d in dictionaries)
        if (d.kind == kind) d,
  ];

  /// Puts the dictionary [id] where [target] is now.
  Library moveDictionary(String id, String target) {
    final from = dictionaries.indexWhere((d) => d.id == id);
    final to = dictionaries.indexWhere((d) => d.id == target);
    if (from < 0 || to < 0 || from == to) return this;
    final next = [...dictionaries];
    next.insert(to, next.removeAt(from));
    return copyWith(dictionaries: next);
  }

  /// Adds a copy right after [source], in no preset yet. It keeps the name
  /// and gets [suffix] in its label, as in "DE-EN-copy".
  Library duplicateDictionary(
    DictionaryEntry source,
    String id,
    String suffix,
  ) {
    final end = RegExp("(^|-)${RegExp.escape(suffix)}\\d*\$");
    final base = source.label.replaceFirst(end, "");
    final marked = base.isEmpty ? suffix : "$base-$suffix";
    var label = marked;
    var number = 2;
    while (dictionaries.any((d) => d.name == source.name && d.label == label)) {
      label = "$marked${number++}";
    }
    final at = dictionaries.indexWhere((d) => d.id == source.id);
    final copy = DictionaryEntry(
      id: id,
      name: source.name,
      label: label,
      web: source.web,
    );
    return copyWith(
      dictionaries: [...dictionaries]
        ..insert(at < 0 ? dictionaries.length : at + 1, copy),
    );
  }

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

  /// Replaces the service with the same id, or adds it at the end.
  Library putService(AiConnection service) => copyWith(
    services: this.service(service.id) == null
        ? [...services, service]
        : [for (final s in services) s.id == service.id ? service : s],
  );

  Library removeService(String id) => copyWith(
    services: [
      for (final s in services)
        if (s.id != id) s,
    ],
  );

  /// Replaces the prompt template with the same id, or adds it at the end.
  Library putPrompt(PromptTemplate prompt) => copyWith(
    prompts: this.prompt(prompt.id) == null
        ? [...prompts, prompt]
        : [for (final p in prompts) p.id == prompt.id ? prompt : p],
  );

  Library removePrompt(String id) => copyWith(
    prompts: [
      for (final p in prompts)
        if (p.id != id) p,
    ],
  );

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

  /// Adds a copy right after [source], named with [suffix].
  Library duplicatePreset(Preset source, String id, String suffix) {
    var name = "${source.name} $suffix";
    var number = 2;
    while (presets.any((p) => p.name == name)) {
      name = "${source.name} $suffix ${number++}";
    }
    final at = presets.indexWhere((p) => p.id == source.id);
    final copy = Preset(
      id: id,
      name: name,
      rule: source.rule,
      enabled: source.enabled,
      dictionaryIds: [...source.dictionaryIds],
    );
    return copyWith(
      presets: [...presets]..insert(at < 0 ? presets.length : at + 1, copy),
    );
  }
}
