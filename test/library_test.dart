import "dart:io";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_store.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/data/language_detector.dart";
import "package:flutter_test/flutter_test.dart";

DictionaryEntry web(String id, {bool enabled = true}) => DictionaryEntry(
  id: id,
  name: "Dict $id",
  enabled: enabled,
  web: WebDictionaryConfig(urlTemplate: "https://example.com/$id/<word>"),
);

void main() {
  final detector = LanguageDetector.fromBytes(
    File("assets/languages.json.gz").readAsBytesSync(),
  );
  group("Library", () {
    test("round-trips through JSON", () {
      final library = Library.empty
          .addDictionary(web("a").copyWith(label: "德英"))
          .addDictionary(web("b", enabled: false))
          .addPreset(
            const Preset(
              id: "p",
              name: "Words",
              dictionaryIds: ["b", "a"],
              rule: PresetRule(
                device: PresetDevice.desktop,
                kind: PresetTextKind.word,
                language: "de",
              ),
            ),
          );
      final back = Library.decode(library.encode());
      expect(back.dictionaries.map((d) => d.id), ["a", "b"]);
      expect(back.dictionary("a")!.label, "德英");
      expect(back.dictionary("a")!.fullName, "Dict a · 德英");
      expect(back.dictionary("b")!.label, "");
      expect(back.dictionary("b")!.fullName, "Dict b");
      expect(back.dictionary("b")!.enabled, isFalse);
      expect(back.presets.single.dictionaryIds, ["b", "a"]);
      expect(back.presets.single.rule, library.presets.single.rule);
    });

    test("lookup follows the preset order and skips disabled", () {
      final library = Library.empty
          .addDictionary(web("a"))
          .addDictionary(web("b", enabled: false))
          .addDictionary(web("c"))
          .addPreset(
            const Preset(id: "p", name: "P", dictionaryIds: ["c", "b", "a"]),
          );
      expect(library.dictionariesFor(library.presets.single).map((d) => d.id), [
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

    test("legacy choices are not persisted", () {
      final library = Library.decode(
        '{"version":1,"currentPreset":"p","presets":[{"id":"p","rule":{"auto":false}}]}',
      );
      expect(library.presets.single.enabled, isTrue);
      expect(library.toJson(), isNot(contains("currentPreset")));
      expect(library.removePreset("p").presets, isEmpty);
    });
  });

  group("preset matching", () {
    test("offline detection, ambiguous priority and unknown language", () {
      const library = Library(
        dictionaries: [DictionaryEntry(id: "d", name: "D")],
        presets: [
          Preset(
            id: "de_word",
            name: "德语查词",
            dictionaryIds: ["d"],
            rule: PresetRule(kind: PresetTextKind.word, language: "de"),
          ),
          Preset(
            id: "de_sent",
            name: "德语查句",
            dictionaryIds: ["d"],
            rule: PresetRule(kind: PresetTextKind.sentence, language: "de"),
          ),
          Preset(
            id: "en_de",
            name: "英德查词",
            dictionaryIds: ["d"],
            rule: PresetRule(kind: PresetTextKind.word, language: "en"),
          ),
        ],
      );
      List<String> pick(Library l, String text) => l
          .matchingPresets(
            PresetTextKind.forText(text),
            detector.detect(text),
            PresetDevice.desktop,
          )
          .map((p) => p.name)
          .toList();
      expect(pick(library, " Ich habe heute keine Zeit. "), ["德语查句"]);
      expect(pick(library, "Guten Morgen"), ["德语查句"]);
      expect(pick(library, "HAUS"), ["德语查词"]);
      expect(pick(library, "house"), ["英德查词"]);
      expect(pick(library, "Gift"), ["德语查词", "英德查词"]);
      expect(pick(library.movePreset(2, 0), "Gift"), ["英德查词", "德语查词"]);
      expect(pick(library, "123"), isEmpty);
      expect(pick(library, "bonjour"), isEmpty);
      expect(pick(library, "good morning"), isEmpty);
      expect(detector.detect("你好"), {"zh"});
      expect(detector.detect("食べる"), {"ja"});
      expect(detector.detect("안녕"), {"ko"});
      expect(detector.detect("привет"), {"ru"});
      expect(detector.detect("Donaudampfschifffahrt"), contains("de"));
    });

    test("word and sentence rules agree with chat prompts", () {
      const chat = WebDictionaryChat(
        inputSelector: "textarea",
        prompt: "W",
        translationPrompt: "S",
      );
      for (final input in ["Hallo!", "  E-Mail  ", "你好。"]) {
        expect(PresetTextKind.forText(input), PresetTextKind.word);
        expect(chat.promptFor(input), "W");
      }
      for (final input in ["Guten Morgen", "a\nb", "a\tb"]) {
        expect(PresetTextKind.forText(input), PresetTextKind.sentence);
        expect(chat.promptFor(input), "S");
      }
    });

    test("enabled devices, duplication and priority survive saving", () {
      const pc = Preset(
        id: "pc",
        name: "PC",
        dictionaryIds: ["a"],
        rule: PresetRule(device: PresetDevice.desktop),
      );
      const off = Preset(id: "off", name: "off", enabled: false);
      final copied = Library.empty
          .addPreset(off)
          .addPreset(pc)
          .duplicatePreset(pc, "copy");
      final library = Library.decode(copied.movePreset(2, 0).encode());
      expect(library.presets.first.name, "PC copy");
      expect(library.presets.first.id, isNot(pc.id));
      expect(library.presets.first.dictionaryIds, ["a"]);
      expect(
        library
            .matchingPresets(PresetTextKind.word, {}, PresetDevice.desktop)
            .map((p) => p.name),
        ["PC copy", "PC"],
      );
      expect(
        library.matchingPresets(PresetTextKind.word, {}, PresetDevice.mobile),
        isEmpty,
      );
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

    test("custom CSS edits persist across reload", () async {
      final store = FileLibraryStore.inDirectory(dir);
      const customCss = "/* 我的自定义规则 */\n.banner { display: none; }";
      final dict = web("pons").copyWith(
        web: const WebDictionaryConfig(
          urlTemplate: "https://example.com/<word>",
          css: customCss,
        ),
      );
      await store.save(Library.empty.addDictionary(dict));
      final reloaded = await store.load();
      expect(reloaded.dictionary("pons")!.web!.css, customCss);
    });

    test("an unreadable library is kept aside", () async {
      File("${dir.path}/library.json").writeAsStringSync("{not json");
      final store = FileLibraryStore.inDirectory(dir);
      expect((await store.load()).dictionaries, isEmpty);
      expect(File("${dir.path}/library.json.broken").existsSync(), isTrue);
    });

    test("settings save and load", () async {
      final store = FileSettingsStore.inDirectory(dir);
      expect((await store.load()).dictionaryWidth, isNull);
      final legacy = AppSettings.fromJson({
        "studyLanguage": "fr",
        "dictionaryWidth": 181,
      });
      await store.save(legacy);
      expect((await store.load()).toJson(), {"dictionaryWidth": 181.0});
    });
  });

  group("Dictionariez import", () {
    const json = """
[
  {"dictName": "DWDS", "windowUrl": "https://www.dwds.de/wb/<word>"},
  {"dictName": "Broken", "windowUrl": "ftp://nowhere"},
  {"dictName": "Chat", "windowUrl": "https://chat.example.com/",
   "inputSelector": "textarea", "prompt": "Explain <word><language>"}
]
""";

    test("reads dictionaries and skips broken ones", () {
      final result = parseDictionariezJson(json);
      expect(result.dictionaries.map((d) => d.name), ["DWDS", "Chat"]);
      expect(result.skippedInvalid, 1);
    });

    test(
      "legacy prompt tokens disappear and explicit reply instructions remain",
      () {
        final chat = parseDictionariezJson(json).dictionaries.last.config.chat!;
        expect(chat.promptFor("Haus"), "Explain Haus");
        final saved = WebDictionaryChat.fromJson({
          "input": "textarea",
          "prompt": "<word><language> 请用中文解释",
          "translationPrompt": "Translate <word><language> into English.",
        });
        expect(saved.promptFor("Haus"), "Haus 请用中文解释");
        expect(
          saved.promptFor("Wie geht es dir?"),
          "Translate Wie geht es dir? into English.",
        );
        expect(
          WebDictionaryApi.fromJson({"prompt": "<word><language>"})
              .promptFor("Haus"),
          "Haus",
        );
      },
    );

    test("web queries encode spaces and punctuation", () {
      final config = WebDictionaryConfig.fromJson({
        "url": "https://example.org/<word>",
        "space": "+",
      });
      expect(
        config.urlFor("  eins  + zwei "),
        "https://example.org/eins%20%2B%20zwei",
      );
    });
  });
}
