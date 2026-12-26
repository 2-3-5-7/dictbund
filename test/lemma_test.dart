import "dart:io";
import "dart:typed_data";

import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";
import "package:dictbund/data/word_analyzer.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  final analyzer = WordAnalyzer(
    LanguageDetector.fromBytes(
      File("assets/languages.json.gz").readAsBytesSync(),
    ),
    {
      for (final code in ["de", "en"])
        code: LemmaLexicon(
          ByteData.sublistView(
            File("assets/lemmas/$code.bin").readAsBytesSync(),
          ),
        ),
    },
  );
  test("German inflection, case and worker fallback", () {
    for (final entry in {
      "Häusern": "Haus",
      "HÄUSER": "Haus",
      "ging": "gehen",
      "Bücher": "Buch",
      "aufzuheben": "aufheben",
      "Fahrt": "Fahrt",
      "fahrt": "fahren",
      "schönen": "schön",
      "Füßen": "Fuß",
      "Zuschauer-innen": "Zuschauerin",
      "durchgeknallte": "durchgeknallt",
    }.entries) {
      final query = analyzer.analyze(entry.key);
      expect(query.languages, contains("de"), reason: entry.key);
      expect(query.baseFor("de"), entry.value, reason: entry.key);
    }
  });
  test("English and unknown words", () {
    for (final entry in {
      "went": "go",
      "children": "child",
      "geese": "goose",
      "running": "run",
      "better": "good",
    }.entries) {
      final query = analyzer.analyze(entry.key);
      expect(query.languages, contains("en"), reason: entry.key);
      expect(query.baseFor("en"), entry.value, reason: entry.key);
    }
    for (final input in [
      "Guten Morgen",
      "Ich ging nach Hause.",
      "你好",
      "123",
      "qzxqzx",
    ]) {
      expect(analyzer.analyze(input).baseFor("de"), input);
    }
  });
  test("ambiguous words use the preset, not a forced language", () {
    final gift = analyzer.analyze("Gift");
    expect(gift.languages, {"de", "en"});
    expect(gift.baseFor("de"), "Gift");
    expect(gift.baseFor("en"), "gift");
    expect(gift.baseFor(""), "Gift");
    final war = analyzer.analyze("war");
    expect(war.languages, containsAll(["en", "de"]));
    expect(war.baseFor("de"), "sein");
    expect(war.baseFor("en"), "war");
    expect(analyzer.analyze("house").languages, {"en"});
    expect(analyzer.analyze("bonjour").languages, {"fr"});
  });
}
