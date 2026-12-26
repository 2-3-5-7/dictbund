import "dart:convert";
import "dart:io";

/// A local lookup model. Closely ranked languages share a vote, so the
/// preset order resolves ties without remembering a previous choice.
class LanguageDetector {
  final Map<String, dynamic> _data;
  LanguageDetector.fromBytes(List<int> bytes)
    : _data =
          jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;

  String get notice => _data["notice"] as String;

  static final _kana = RegExp(r"[\u3041-\u30ff\uff66-\uff9f]");
  static final _hangul = RegExp(r"[\uac00-\ud7af\u1100-\u11ff\u3130-\u318f]");
  static final _han = RegExp(r"[\u3400-\u9fff\uf900-\ufaff]");
  static final _russian = RegExp(r"[а-яё]");
  static final _latin = RegExp(r"[a-zà-öø-ÿā-ž]+");

  // The wordfreq lists are case-folded (e.g. Straße is stored as strasse).
  String _fold(String word) => word.toLowerCase().replaceAll("ß", "ss");

  bool hasWord(String word) => _data["words"].containsKey(_fold(word));

  Set<String> detect(String query) {
    final text = _fold(query);
    if (_kana.hasMatch(text)) return {"ja"};
    if (_hangul.hasMatch(text)) return {"ko"};
    if (_han.hasMatch(text)) return {"zh"};
    if (_russian.hasMatch(text)) return {"ru"};

    final votes = <String, int>{};
    for (final token in _latin.allMatches(text)) {
      final word = token[0]!;
      final codes = _data["words"][word] as String? ?? _guess(word);
      for (var i = 0; i < codes.length; i += 2) {
        final code = codes.substring(i, i + 2);
        votes[code] = (votes[code] ?? 0) + 1;
      }
    }
    if (votes.isEmpty) return {};
    final best = votes.values.reduce((a, b) => a > b ? a : b);
    return {
      for (final e in votes.entries)
        if (e.value == best) e.key,
    };
  }

  // Unknown words and compounds: compare the costs of overlapping triples,
  // including the beginning and end of the word.
  String _guess(String word) {
    if (word.length < 3) return "";
    final languages = _data["languages"] as List;
    final costs = List<int>.filled(languages.length, 0);
    final padded = "^$word\$";
    var hits = 0;
    for (var i = 0; i < word.length; i++) {
      final gram = _data["trigrams"][padded.substring(i, i + 3)] as List?;
      if (gram == null) continue;
      hits++;
      for (var j = 0; j < costs.length; j++) {
        costs[j] += gram[j] as int;
      }
    }
    if (hits < 2 || hits * 2 < word.length) return "";
    final min = costs.reduce((a, b) => a < b ? a : b);
    return [
      for (var j = 0; j < costs.length; j++)
        if (costs[j] <= min + hits) languages[j],
    ].join();
  }
}
