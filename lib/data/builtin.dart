// Adds the built-in dictionaries (builtin_json.dart) and three presets.

import "package:dictbund/data/builtin_json.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";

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

/// The first one is switched to after adding them.
const builtInPresets = [
  BuiltInPreset(
    "德语查词",
    PresetRule(auto: true, kind: PresetTextKind.word, language: "de"),
    _germanWords,
  ),
  BuiltInPreset(
    "德语查句",
    PresetRule(auto: true, kind: PresetTextKind.sentence, language: "de"),
    _germanSentences,
  ),
  BuiltInPreset("英德查词", PresetRule(), _englishToGerman),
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
/// When no preset was in use, the first new one is selected.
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
  String? firstNew;
  var presets = 0;
  for (final preset in builtInPresets) {
    if (presetNames.contains(preset.name)) continue;
    final created = Preset(
      id: id(),
      name: preset.name,
      rule: preset.rule,
      dictionaryIds: [for (final name in preset.dictionaries) ?ids[name]],
    );
    firstNew ??= created.id;
    next = next.addPreset(created);
    presets++;
  }
  if (library.currentPresetId == null && firstNew != null) {
    next = next.selectPreset(firstNew);
  }
  return BuiltInResult(next, added, presets);
}
