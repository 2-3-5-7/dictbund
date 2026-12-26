import "package:dictbund/data/lemma_lexicon.dart";

/// Dart port of the project's German Cloudflare worker (non-greedy mode).
/// Only run for a German lookup after a surface-form miss. A heuristic
/// match must not count as evidence that the input language is German.
class GermanRules {
  static final _noun = RegExp(
    r"(?:erei|heit|keit|ion|schaft|tät|[^jlz]ung)(en)?$|"
    r"(?:euse|icen|logie)(n)?$|"
    r"(?:bold|[^hkl]ling|ment)(e?[ns]?)?$|"
    r"(?:ikus)(sen?)?$|"
    r"(?:erl|iker|[^e]iter)([ns])?$|"
    r"(?:gramm|[^ä]nom)(e?s|en)?$|"
    r"(?:eur)(en?|s)?$|"
    r"(?:ar|lein|stan|um)(s)?$",
    caseSensitive: false,
  );
  static const _exceptions = {
    "Reutlingen",
    "Solingen",
    "Flözlingen",
    "Überlingen",
    "Tuttlingen",
    "Kaufbeuren",
    "Ländereien",
    "Départements",
  };
  static final _plural = RegExp(r"(?:Innen|\*innen|\*Innen|-innen|_innen)$");
  static final _adjective = RegExp(
    r"^(.{4,}(?:artig|esk|oid|op|phil|phob|selig|schig))(?:er|e?st)?(?:e|em|en|er|es)?$",
  );
  static final _past = RegExp(r"^(.{2,}ge.+?[^aes]t)(?:e|em|er|es)$");
  static final _present = RegExp(r"^(.{2,}end)(?:em|es|er)$");
  static final _prefix = RegExp(
    r"^(?:wieder|weiter|nieder|runter|durch|gegen|hinzu|innen|unter|neben|"
    r"heim|miss|nach|raus|rein|über|auf|aus|ein|ent|her|hin|los|mit|"
    r"ran|rum|ver|vor|weg|zer|ab|an|be|da|er|um)(?!zu)",
  );

  static String? _suffix(String word) {
    if (word.length < 7) return null;
    if (word[0] == word[0].toUpperCase()) {
      if (_exceptions.contains(word)) return null;
      final match = _noun.firstMatch(word);
      if (match != null) {
        for (var i = 1; i <= match.groupCount; i++) {
          final ending = match[i];
          if (ending != null && ending.isNotEmpty) {
            return word.substring(0, word.length - ending.length);
          }
        }
        return word;
      }
      if (_plural.hasMatch(word)) return word.replaceFirst(_plural, ":innen");
      if (word.endsWith("erinnen") &&
          !const {"Bardierinnen", "Gerinnen"}.contains(word)) {
        return word.substring(0, word.length - 3);
      }
      return null;
    }
    if (!"emnrs".contains(word[word.length - 1])) return null;
    final adj = _adjective.firstMatch(word)?[1];
    if (adj != null) return adj.toLowerCase();
    final past = _past.firstMatch(word)?[1]?.toLowerCase();
    if (past != null &&
        !const {
          "abgespeckt",
          "mitgeliefert",
          "angewandt",
          "herausgebracht",
          "angekratzt",
        }.contains(past)) {
      return past;
    }
    final present = _present.firstMatch(word)?[1];
    if (present != null &&
        !present.endsWith("anwend") &&
        !present.endsWith("vorsitzend")) {
      return present;
    }
    return null;
  }

  static String? fallback(String word, LemmaLexicon lexicon) {
    final separator = word.lastIndexOf(RegExp("[-_]"));
    if (separator >= 0 && separator < word.length - 1) {
      final combined = lexicon.lookup(word.replaceAll(RegExp("[-_]"), ""));
      if (combined != null) return combined;
      final last = lexicon.lookup(word.substring(separator + 1));
      if (last != null) return word.substring(0, separator + 1) + last;
    }
    final derived = _suffix(word);
    if (derived != null) return derived;
    final prefix = _prefix.firstMatch(word);
    if (prefix == null || prefix.end == word.length) return null;
    final stem = lexicon.lookup(word.substring(prefix.end));
    return stem == null
        ? null
        : word.substring(0, prefix.end) + stem.toLowerCase();
  }
}
