import "package:dictbund/data/german_rules.dart";
import "package:dictbund/data/language_detector.dart";
import "package:dictbund/data/lemma_lexicon.dart";

/// Keep the input intact: a change of preset or of the lookup switch
/// should never run detection on a previously lemmatized word.
class LookupText {
  final String original;
  final Set<String> languages;
  final Map<String, String> _forms;
  const LookupText(this.original, this.languages, this._forms);
  static const empty = LookupText("", {}, {});

  String baseFor(String language) {
    if (language.isNotEmpty) return _forms[language] ?? original;
    final forms = {for (final code in languages) ?_forms[code]};
    return forms.length == 1 ? forms.first : original;
  }
}

class WordAnalyzer {
  final LanguageDetector detector;
  final Map<String, LemmaLexicon> dictionaries;
  const WordAnalyzer(this.detector, this.dictionaries);

  static final _word = RegExp(
    r"^[a-zA-ZäöüÄÖÜßẞ]+(?:[-_*'’][a-zA-ZäöüÄÖÜßẞ]+)*$",
  );

  LookupText analyze(String input) {
    final query = input.trim();
    final guesses = detector.detect(query);
    if (query.length > 128 || !_word.hasMatch(query)) {
      return LookupText(query, guesses, {});
    }

    final hits = <String, String>{
      for (final entry in dictionaries.entries)
        entry.key: ?entry.value.lookup(query),
    };
    // Prefer frequency evidence when two lexicons contain the same spelling
    // (e.g. house/House). A sole hit can correct an unreliable trigram guess.
    final common = guesses.intersection(hits.keys.toSet());
    final known = detector.hasWord(query);
    final languages = hits.isEmpty || (known && common.isEmpty)
        ? guesses
        : <String>{
            if (known)
              ...guesses.where((code) => !dictionaries.containsKey(code)),
            if (common.isEmpty) ...hits.keys else ...common,
          };
    // Shared lowercase entries such as "war" and "die" are real ambiguities.
    // A capitalized loanword alone should not make "house" a German lookup.
    if (query.length <= 4 &&
        common.isNotEmpty &&
        hits.length > 1 &&
        hits.keys.every(
          (code) => dictionaries[code]!.exact(query.toLowerCase()) != null,
        )) {
      languages.addAll(hits.keys);
    }
    if (languages.contains("de") &&
        !hits.containsKey("de") &&
        dictionaries["de"] != null) {
      final derived = GermanRules.fallback(query, dictionaries["de"]!);
      if (derived != null) hits["de"] = derived;
    }
    return LookupText(query, languages, hits);
  }
}
