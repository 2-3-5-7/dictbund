import "dart:io";

import "package:dictbund/data/builtin.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:flutter_test/flutter_test.dart";

DictionaryEntry web(String id, {bool enabled = true}) => DictionaryEntry(
  id: id,
  name: "Dict $id",
  enabled: enabled,
  web: WebDictionaryConfig(urlTemplate: "https://example.com/$id/<word>"),
);

void main() {
  group("Library", () {
    test("round-trips through JSON", () {
      final library = Library.empty
          .addDictionary(web("a"))
          .addDictionary(web("b", enabled: false))
          .addPreset(
            const Preset(
              id: "p",
              name: "Words",
              dictionaryIds: ["b", "a"],
              rule: PresetRule(
                auto: true,
                kind: PresetTextKind.word,
                language: "de",
              ),
            ),
          )
          .selectPreset("p");
      final back = Library.decode(library.encode());
      expect(back.dictionaries.map((d) => d.id), ["a", "b"]);
      expect(back.dictionary("b")!.enabled, isFalse);
      expect(back.currentPreset!.dictionaryIds, ["b", "a"]);
      expect(back.currentPreset!.rule, library.currentPreset!.rule);
    });

    test("lookup follows the preset order and skips disabled", () {
      final library = Library.empty
          .addDictionary(web("a"))
          .addDictionary(web("b", enabled: false))
          .addDictionary(web("c"))
          .addPreset(
            const Preset(id: "p", name: "P", dictionaryIds: ["c", "b", "a"]),
          );
      expect(library.lookupDictionaries.map((d) => d.id), ["a", "c"]);
      expect(library.selectPreset("p").lookupDictionaries.map((d) => d.id), [
        "c",
        "a",
      ]);
    });

    test("removing a dictionary takes it out of presets", () {
      final library = Library.empty
          .addDictionary(web("a"))
          .addDictionary(web("b"))
          .addPreset(
            const Preset(id: "p", name: "P", dictionaryIds: ["a", "b"]),
          )
          .removeDictionary("a");
      expect(library.preset("p")!.dictionaryIds, ["b"]);
    });

    test("removing the current preset clears it", () {
      final library = Library.empty
          .addPreset(const Preset(id: "p", name: "P"))
          .selectPreset("p")
          .removePreset("p");
      expect(library.currentPresetId, isNull);
    });

    test("a missing current preset is dropped on load", () {
      final library = Library.decode(
        '{"format":"dictbund-library","version":1,"currentPreset":"gone"}',
      );
      expect(library.currentPresetId, isNull);
    });
  });

  group("built-ins", () {
    test("adds dictionaries and presets once", () {
      final first = addBuiltIns(Library.empty);
      expect(first.addedDictionaries, greaterThan(15));
      expect(first.addedPresets, 3);
      expect(first.library.currentPreset!.name, "德语查词");
      for (final preset in first.library.presets) {
        expect(preset.dictionaryIds, isNotEmpty);
        for (final id in preset.dictionaryIds) {
          expect(first.library.dictionary(id), isNotNull);
        }
      }
      final again = addBuiltIns(first.library);
      expect(again.addedDictionaries, 0);
      expect(again.addedPresets, 0);
    });

    test("every built-in dictionary has a usable address", () {
      for (final d in builtInDictionaries()) {
        expect(d.config.problem, isNull, reason: d.name);
      }
    });

    test("auto presets pick words and sentences", () {
      final library = addBuiltIns(Library.empty).library;
      String? pick(Library l, String text) => autoPresetFor(l, text, "de");
      final sentence = pick(library, "Ich habe heute keine Zeit.");
      expect(library.preset(sentence!)!.name, "德语查句");
      final moved = library.selectPreset(sentence);
      expect(moved.preset(pick(moved, "Haus")!)!.name, "德语查词");
      // A preset chosen by hand stays.
      final manual = library.presets.firstWhere((p) => !p.rule.auto);
      expect(pick(library.selectPreset(manual.id), "Haus"), isNull);
      // Another study language fits no built-in preset.
      expect(autoPresetFor(library, "Haus", "fr"), isNull);
    });
  });

  group("stores", () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync("dictbund"));
    tearDown(() => dir.deleteSync(recursive: true));

    test("library file saves and loads", () async {
      final store = FileLibraryStore.inDirectory(dir);
      expect((await store.load()).dictionaries, isEmpty);
      await store.save(Library.empty.addDictionary(web("a")));
      expect((await store.load()).dictionaries.single.id, "a");
      expect(File("${dir.path}/library.json.tmp").existsSync(), isFalse);
    });

    test("an unreadable library is kept aside", () async {
      File("${dir.path}/library.json").writeAsStringSync("{not json");
      final store = FileLibraryStore.inDirectory(dir);
      expect((await store.load()).dictionaries, isEmpty);
      expect(File("${dir.path}/library.json.broken").existsSync(), isTrue);
    });

    test("settings save and load", () async {
      final store = FileSettingsStore.inDirectory(dir);
      expect((await store.load()).appearance, Appearance.system);
      await store.save(
        const AppSettings(appearance: Appearance.dark, studyLanguage: "fr"),
      );
      final back = await store.load();
      expect(back.appearance, Appearance.dark);
      expect(back.studyLanguage, "fr");
    });
  });

  group("Dictionariez import", () {
    const json = """
[
  {"dictName": "DWDS", "windowUrl": "https://www.dwds.de/wb/<word>"},
  {"dictName": "Broken", "windowUrl": "ftp://nowhere"},
  {"dictName": "Chat", "windowUrl": "https://chat.example.com/",
   "inputSelector": "textarea", "prompt": "Explain <word> in <language>"}
]
""";

    test("reads dictionaries and skips broken ones", () {
      final result = parseDictionariezJson(json);
      expect(result.dictionaries.map((d) => d.name), ["DWDS", "Chat"]);
      expect(result.skippedInvalid, 1);
    });

    test("adds only names not taken yet", () {
      final result = parseDictionariezJson(json);
      final first = addImported(Library.empty, result.dictionaries);
      expect(first.added, 2);
      final again = addImported(first.library, result.dictionaries);
      expect(again.added, 0);
    });

    test("fills the study language into questions", () {
      const chat = WebDictionaryChat(
        inputSelector: "textarea",
        prompt: "Explain <word> in <language>",
      );
      expect(chat.promptFor("Haus", language: "de"), "Explain Haus in German");
    });
  });
}
