// Adds the built-in dictionaries (builtin_json.dart) and three presets.

import "package:dictbund/data/builtin_json.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/web/css_tools.dart";

/// A preset made from built-in dictionaries, by name.
class BuiltInPreset {
  final String name;
  final PresetRule rule;
  final List<String> dictionaries;

  const BuiltInPreset(this.name, this.rule, this.dictionaries);
}

const _germanWords = [
  "PONS (DE-EN)",
  "Cambridge (DE-EN)",
  "Langenscheidt (DE-EN)",
  "Collins (DE-EN)",
  "Eudic German (zh-CN)",
  "DWDS (DE-DE)",
  "Duden (DE-DE)",
  "Verbformen (Dict)",
  "Verbformen (Forms)",
  "Reverso (DE-EN)",
  "DeepSeek Definition (zh-CN)",
];

const _germanSentences = [
  "DeepSeek Definition (zh-CN)",
  "Yuanbao Definition (zh-CN)",
  "ChatGPT Definition (zh-CN)",
  "Claude Definition (zh-CN)",
  "Grok Definition (zh-CN)",
  "Gemini Definition (zh-CN)",
];

const _englishToGerman = [
  "Cambridge (EN-DE)",
  "Langenscheidt (EN-DE)",
  "Collins (EN-DE)",
  "PONS (EN-DE)",
  "Reverso (EN-DE)",
];

const builtInPresets = [
  BuiltInPreset(
    "德语查词",
    PresetRule(kind: PresetTextKind.word, language: "de"),
    _germanWords,
  ),
  BuiltInPreset(
    "德语查句",
    PresetRule(kind: PresetTextKind.sentence, language: "de"),
    _germanSentences,
  ),
  BuiltInPreset(
    "英德查词",
    PresetRule(kind: PresetTextKind.word, language: "en"),
    _englishToGerman,
  ),
];

List<ImportedWebDictionary> builtInDictionaries() =>
    parseDictionariezJson(pnlDefaultDictionariesJson).dictionaries;

class BuiltInResult {
  final Library library;
  final int addedDictionaries;
  final int addedPresets;

  const BuiltInResult(this.library, this.addedDictionaries, this.addedPresets);
}

/// Adds the built-in dictionaries whose names are not taken yet and the
/// presets whose names are not taken yet; nothing existing is changed.
BuiltInResult addBuiltIns(Library library, {String Function() id = newId}) {
  var next = library;
  final ids = {for (final d in library.dictionaries) d.name: d.id};
  var added = 0;
  for (final dict in builtInDictionaries()) {
    if (ids.containsKey(dict.name)) continue;
    final entry = DictionaryEntry(id: id(), name: dict.name, web: dict.config);
    ids[dict.name] = entry.id;
    next = next.addDictionary(entry);
    added++;
  }
  final presetNames = {for (final p in library.presets) p.name};
  var presets = 0;
  for (final preset in builtInPresets) {
    if (presetNames.contains(preset.name)) continue;
    final created = Preset(
      id: id(),
      name: preset.name,
      rule: preset.rule,
      dictionaryIds: [for (final name in preset.dictionaries) ?ids[name]],
    );
    next = next.addPreset(created);
    presets++;
  }
  return BuiltInResult(next, added, presets);
}

/// Old manual presets had no query constraints. Only migrate unchanged
/// built-ins, identified by their name, original rule and dictionary order.
Library upgradeBuiltinRules(Library library) {
  Preset upgrade(Preset preset) {
    if (preset.rule != const PresetRule()) return preset;
    for (final source in builtInPresets) {
      if (source.name != preset.name ||
          source.dictionaries.length != preset.dictionaryIds.length) {
        continue;
      }
      if (source.dictionaries.indexed.every(
        (pair) =>
            library.dictionary(preset.dictionaryIds[pair.$1])?.name == pair.$2,
      )) {
        return preset.copyWith(rule: source.rule);
      }
    }
    return preset;
  }

  return library.copyWith(presets: library.presets.map(upgrade).toList());
}

/// Upgrades unchanged, comment-free built-in CSS in existing libraries to the
/// commented built-in version so users immediately get readable rules in the
/// CSS workbench without overwriting any custom edits.
Library upgradeBuiltinCss(Library library) {
  final builtins = {
    for (final d in builtInDictionaries())
      if (d.config.css.contains("/*"))
        d.name: (
          url: d.config.urlTemplate,
          css: d.config.css,
          normalized: normalizeCssForCompare(d.config.css),
        ),
  };
  var changed = false;
  final upgraded = [
    for (final entry in library.dictionaries)
      () {
        final web = entry.web;
        final source = builtins[entry.name];
        if (web == null ||
            source == null ||
            web.urlTemplate != source.url ||
            (web.css.contains("/*") && !web.css.contains("/* ============"))) {
          return entry;
        }
        if (normalizeCssForCompare(web.css) != source.normalized) {
          return entry;
        }
        changed = true;
        return entry.copyWith(web: web.copyWith(css: source.css));
      }(),
  ];
  return changed ? library.copyWith(dictionaries: upgraded) : library;
}
