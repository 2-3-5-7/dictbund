// Lookup history with per-word frequency tracking and lemma aggregation,
// stored separately from library.json so it can be synced or exported (e.g.
// to Anki) without touching dictionary configuration.

import "dart:convert";

import "package:dictbund/data/library.dart";

class HistoryEntry {
  /// Stable deduplication key combining language and canonical word/sentence.
  final String key;

  /// Canonical display text (lemma for words when enabled, else trimmed query).
  final String word;

  /// Language code (`de`, `en`, ...), or empty when unknown.
  final String language;

  /// Whether this entry is a single word or a phrase/sentence.
  final PresetTextKind kind;

  /// Original inflected/surface forms looked up under this entry (excluding
  /// exact duplicates of [word]), capped to keep records compact.
  final List<String> forms;

  /// Total number of times this entry has been looked up.
  final int count;

  final DateTime firstSeen;
  final DateTime lastSeen;

  const HistoryEntry({
    required this.key,
    required this.word,
    required this.language,
    required this.kind,
    this.forms = const [],
    required this.count,
    required this.firstSeen,
    required this.lastSeen,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    final word = (json["word"] as String? ?? "").trim();
    final language = (json["language"] as String? ?? "").trim();
    final kind = PresetTextKind.fromName(json["kind"] as String?);
    final rawKey = json["key"] as String?;
    final now = DateTime.now().toUtc();
    return HistoryEntry(
      key: rawKey != null && rawKey.isNotEmpty
          ? rawKey
          : historyKeyFor(word: word, language: language, kind: kind),
      word: word,
      language: language,
      kind: kind == PresetTextKind.any ? PresetTextKind.forText(word) : kind,
      forms: [
        for (final f in json["forms"] as List? ?? const [])
          if (f is String && f.trim().isNotEmpty) f.trim(),
      ],
      count: ((json["count"] as num?)?.toInt() ?? 1).clamp(1, 1 << 30),
      firstSeen:
          DateTime.tryParse(json["firstSeen"] as String? ?? "")?.toUtc() ?? now,
      lastSeen:
          DateTime.tryParse(json["lastSeen"] as String? ?? "")?.toUtc() ?? now,
    );
  }

  Map<String, dynamic> toJson() => {
    "key": key,
    "word": word,
    if (language.isNotEmpty) "language": language,
    "kind": kind.name,
    if (forms.isNotEmpty) "forms": forms,
    "count": count,
    "firstSeen": firstSeen.toIso8601String(),
    "lastSeen": lastSeen.toIso8601String(),
  };

  HistoryEntry copyWith({
    String? word,
    String? language,
    PresetTextKind? kind,
    List<String>? forms,
    int? count,
    DateTime? firstSeen,
    DateTime? lastSeen,
  }) => HistoryEntry(
    key: key,
    word: word ?? this.word,
    language: language ?? this.language,
    kind: kind ?? this.kind,
    forms: forms ?? this.forms,
    count: count ?? this.count,
    firstSeen: firstSeen ?? this.firstSeen,
    lastSeen: lastSeen ?? this.lastSeen,
  );
}

String _cleanQuery(String text) => text.trim().replaceAll(RegExp(r"\s+"), " ");

/// Builds the canonical deduplication key for a lookup.
/// German preserves casing so nouns (`Weg`) and non-nouns (`weg`) stay distinct.
String historyKeyFor({
  required String word,
  required String language,
  required PresetTextKind kind,
}) {
  final cleaned = _cleanQuery(word);
  final normalized = language == "de" ? cleaned : cleaned.toLowerCase();
  return "$language:${kind.name}:$normalized";
}

class LookupHistory {
  static const formatVersion = 1;
  static const defaultMaxEntries = 5000;
  static const _maxFormsPerEntry = 12;

  final List<HistoryEntry> entries;

  const LookupHistory([this.entries = const []]);

  static const empty = LookupHistory();

  bool get isEmpty => entries.isEmpty;
  int get length => entries.length;

  /// Words looked up at least [minCount] times, for protecting frequent words
  /// during cache eviction.
  Set<String> frequentWords({int minCount = 2}) => {
    for (final e in entries)
      if (e.count >= minCount) ...[
        e.word.toLowerCase(),
        for (final f in e.forms) f.toLowerCase(),
      ],
  };

  List<HistoryEntry> byRecent() =>
      [...entries]..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));

  List<HistoryEntry> byFrequency() => [...entries]
    ..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : b.lastSeen.compareTo(a.lastSeen);
    });

  /// Records a lookup, merging inflected forms under [canonical] and bumping
  /// the frequency count. When exceeding [maxEntries], single-lookup oldest
  /// entries are evicted first so frequent words are preserved.
  LookupHistory record({
    required String original,
    required String canonical,
    required String language,
    required PresetTextKind kind,
    DateTime? at,
    int maxEntries = defaultMaxEntries,
  }) {
    final cleanedOriginal = _cleanQuery(original);
    final cleanedCanonical = _cleanQuery(canonical);
    if (cleanedCanonical.isEmpty) return this;
    final resolvedKind = kind == PresetTextKind.any
        ? PresetTextKind.forText(cleanedCanonical)
        : kind;
    final key = historyKeyFor(
      word: cleanedCanonical,
      language: language,
      kind: resolvedKind,
    );
    final now = (at ?? DateTime.now()).toUtc();

    final list = [...entries];
    final existingIdx = list.indexWhere((e) => e.key == key);
    if (existingIdx >= 0) {
      final existing = list[existingIdx];
      final forms = [...existing.forms];
      if (cleanedOriginal.isNotEmpty &&
          cleanedOriginal != existing.word &&
          !forms.contains(cleanedOriginal)) {
        forms.add(cleanedOriginal);
        if (forms.length > _maxFormsPerEntry) {
          forms.removeAt(0);
        }
      }
      list[existingIdx] = existing.copyWith(
        forms: forms,
        count: existing.count + 1,
        lastSeen: now,
      );
    } else {
      list.add(
        HistoryEntry(
          key: key,
          word: cleanedCanonical,
          language: language,
          kind: resolvedKind,
          forms:
              cleanedOriginal.isNotEmpty && cleanedOriginal != cleanedCanonical
              ? [cleanedOriginal]
              : const [],
          count: 1,
          firstSeen: now,
          lastSeen: now,
        ),
      );
    }

    if (maxEntries > 0 && list.length > maxEntries) {
      // Evict lowest-frequency, oldest-seen entries first (protects frequent words).
      final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
      indexed.sort((a, b) {
        final aFrequent = a.$2.count >= 2 ? 1 : 0;
        final bFrequent = b.$2.count >= 2 ? 1 : 0;
        if (aFrequent != bFrequent) return aFrequent.compareTo(bFrequent);
        final byCount = a.$2.count.compareTo(b.$2.count);
        if (byCount != 0) return byCount;
        return a.$2.lastSeen.compareTo(b.$2.lastSeen);
      });
      final dropCount = list.length - maxEntries;
      final toDrop = {for (var i = 0; i < dropCount; i++) indexed[i].$1};
      return LookupHistory([
        for (var i = 0; i < list.length; i++)
          if (!toDrop.contains(i)) list[i],
      ]);
    }
    return LookupHistory(list);
  }

  LookupHistory remove(String key) => LookupHistory([
    for (final e in entries)
      if (e.key != key) e,
  ]);

  LookupHistory clear() => empty;

  factory LookupHistory.fromJson(Map<String, dynamic> json) => LookupHistory([
    for (final item in json["entries"] as List? ?? const [])
      if (item is Map && (item["word"] as String? ?? "").trim().isNotEmpty)
        HistoryEntry.fromJson(item.cast<String, dynamic>()),
  ]);

  Map<String, dynamic> toJson() => {
    "format": "dictbund-history",
    "version": formatVersion,
    "entries": [for (final e in byRecent()) e.toJson()],
  };

  String encode() => const JsonEncoder.withIndent(" ").convert(toJson());

  static LookupHistory decode(String text) =>
      LookupHistory.fromJson((jsonDecode(text) as Map).cast<String, dynamic>());
}
