// Persistent LRU cache for AI API dictionary conversations, stored in
// api_cache.json separately from library.json. Protects frequent words from
// eviction and invalidates automatically when service, model, or initial
// prompt changes. Supports multi-turn messages while remaining backwards
// compatible with single-turn cached entries.

import "dart:convert";

import "package:dictbund/api/ai_client.dart";

class ApiCacheEntry {
  final String key;

  /// The looked-up word or sentence (useful for inspection and Anki export).
  final String query;

  /// Human-readable dictionary name when cached.
  final String dictionaryName;

  /// Resolved AI service name (e.g. `openrouter`, `deepseek`, `custom`).
  final String service;

  /// Resolved model id (e.g. `deepseek-chat`).
  final String model;

  /// Exact rendered initial prompt that keys this conversation.
  final String prompt;

  /// Canonical signature of reasoning/extra options (empty for default).
  final String options;

  /// Full conversation history (first user turn + assistant reply + follow-ups).
  final List<AiMessage> messages;

  final DateTime createdAt;
  final DateTime lastUsedAt;

  const ApiCacheEntry({
    required this.key,
    required this.query,
    required this.dictionaryName,
    required this.service,
    required this.model,
    required this.prompt,
    this.options = "",
    required this.messages,
    required this.createdAt,
    required this.lastUsedAt,
  });

  /// First assistant reply (for legacy callers and quick inspection).
  String get response {
    for (final m in messages) {
      if (m.isAssistant && m.content.trim().isNotEmpty) return m.content;
    }
    return "";
  }

  int get approxBytes {
    var total = utf8.encode(prompt).length + utf8.encode(query).length + 128;
    for (final m in messages) {
      total += utf8.encode(m.content).length + 16;
    }
    return total;
  }

  factory ApiCacheEntry.fromJson(Map<String, dynamic> json) {
    final service = (json["service"] as String? ?? "").trim();
    final model = (json["model"] as String? ?? "").trim();
    final prompt = json["prompt"] as String? ?? "";
    final options = (json["options"] as String? ?? "").trim();
    final now = DateTime.now().toUtc();
    final rawKey = json["key"] as String?;
    final rawMessages = json["messages"];
    final List<AiMessage> messages;
    if (rawMessages is List && rawMessages.isNotEmpty) {
      messages = [
        for (final item in rawMessages)
          if (item is Map) AiMessage.fromJson(item.cast<String, dynamic>()),
      ];
    } else {
      final legacy = json["response"] as String? ?? "";
      messages = legacy.isEmpty
          ? const []
          : [AiMessage.user(prompt), AiMessage.assistant(legacy)];
    }
    return ApiCacheEntry(
      key: rawKey != null && rawKey.isNotEmpty
          ? rawKey
          : apiCacheKey(
              service: service,
              model: model,
              prompt: prompt,
              options: options,
            ),
      query: (json["query"] as String? ?? "").trim(),
      dictionaryName: (json["dictionaryName"] as String? ?? "").trim(),
      service: service,
      model: model,
      prompt: prompt,
      options: options,
      messages: messages,
      createdAt:
          DateTime.tryParse(json["createdAt"] as String? ?? "")?.toUtc() ?? now,
      lastUsedAt:
          DateTime.tryParse(json["lastUsedAt"] as String? ?? "")?.toUtc() ??
          now,
    );
  }

  Map<String, dynamic> toJson() => {
    "key": key,
    "query": query,
    if (dictionaryName.isNotEmpty) "dictionaryName": dictionaryName,
    "service": service,
    "model": model,
    "prompt": prompt,
    if (options.isNotEmpty) "options": options,
    "response": response,
    "messages": [for (final m in messages) m.toJson()],
    "createdAt": createdAt.toIso8601String(),
    "lastUsedAt": lastUsedAt.toIso8601String(),
  };

  ApiCacheEntry copyWith({
    String? dictionaryName,
    List<AiMessage>? messages,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  }) => ApiCacheEntry(
    key: key,
    query: query,
    dictionaryName: dictionaryName ?? this.dictionaryName,
    service: service,
    model: model,
    prompt: prompt,
    options: options,
    messages: messages ?? this.messages,
    createdAt: createdAt ?? this.createdAt,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );
}

/// Deterministic, collision-resistant cache key for
/// `(service, model, prompt, options)`. When [options] is empty, matches the
/// legacy key format so existing cached entries remain valid.
String apiCacheKey({
  required String service,
  required String model,
  required String prompt,
  String options = "",
}) {
  final material = options.isEmpty ? prompt : "$prompt\u0000$options";
  final bytes = utf8.encode(material);
  // Two independent 32-bit FNV-1a hashes + length keep keys short and stable.
  var h1 = 0x811c9dc5;
  var h2 = 0x050c5d1f;
  for (final b in bytes) {
    h1 = ((h1 ^ b) * 0x01000193) & 0xffffffff;
    h2 = ((h2 ^ (b + 17)) * 0x01000193) & 0xffffffff;
  }
  final hex =
      "${h1.toRadixString(16).padLeft(8, "0")}${h2.toRadixString(16).padLeft(8, "0")}_${bytes.length}";
  return "${service.toLowerCase()}|$model|$hex";
}

class ApiCache {
  static const formatVersion = 2;
  static const defaultMaxEntries = 1000;
  static const defaultMaxBytes = 10 * 1024 * 1024; // 10 MB

  final List<ApiCacheEntry> entries;

  const ApiCache([this.entries = const []]);

  static const empty = ApiCache();

  bool get isEmpty => entries.isEmpty;
  int get length => entries.length;
  int get totalBytes => entries.fold(0, (sum, e) => sum + e.approxBytes);

  /// Fast synchronous check whether any entry matches [prompt] (optionally
  /// constrained by explicit [provider], [model], and [options]).
  bool hasCandidate({
    required String prompt,
    String provider = "",
    String model = "",
    String options = "",
  }) {
    final p = provider.trim().toLowerCase();
    final m = model.trim();
    for (final e in entries) {
      if (e.prompt != prompt) continue;
      if (e.options != options) continue;
      if (p.isNotEmpty && e.service.toLowerCase() != p) continue;
      if (m.isNotEmpty && e.model != m) continue;
      return true;
    }
    return false;
  }

  /// Exact lookup by resolved `(service, model, prompt, options)`.
  ApiCacheEntry? find({
    required String service,
    required String model,
    required String prompt,
    String options = "",
  }) {
    final key = apiCacheKey(
      service: service,
      model: model,
      prompt: prompt,
      options: options,
    );
    for (final e in entries) {
      if (e.key == key && e.prompt == prompt && e.options == options) return e;
    }
    return null;
  }

  /// Updates [lastUsedAt] on a cache hit.
  ApiCache touch(String key, {DateTime? at}) {
    final idx = entries.indexWhere((e) => e.key == key);
    if (idx < 0) return this;
    final now = (at ?? DateTime.now()).toUtc();
    final next = [...entries];
    next[idx] = next[idx].copyWith(lastUsedAt: now);
    return ApiCache(next);
  }

  /// Inserts or replaces a conversation entry and applies LRU eviction when
  /// exceeding [maxEntries] or [maxBytes]. Entries whose query is in
  /// [protectedQueries] (high-frequency lookup words) are evicted only last.
  ApiCache put({
    required String query,
    required String dictionaryName,
    required String service,
    required String model,
    required String prompt,
    String options = "",
    String? response,
    List<AiMessage>? messages,
    DateTime? at,
    Set<String> protectedQueries = const {},
    int maxEntries = defaultMaxEntries,
    int maxBytes = defaultMaxBytes,
  }) {
    final resolvedMessages = messages != null && messages.isNotEmpty
        ? List<AiMessage>.unmodifiable(messages)
        : (response != null && response.trim().isNotEmpty
              ? List<AiMessage>.unmodifiable([
                  AiMessage.user(prompt),
                  AiMessage.assistant(response),
                ])
              : const <AiMessage>[]);
    if (!resolvedMessages.any(
      (m) => m.isAssistant && m.content.trim().isNotEmpty,
    )) {
      return this;
    }
    final now = (at ?? DateTime.now()).toUtc();
    final key = apiCacheKey(
      service: service,
      model: model,
      prompt: prompt,
      options: options,
    );
    final entry = ApiCacheEntry(
      key: key,
      query: query.trim(),
      dictionaryName: dictionaryName.trim(),
      service: service.toLowerCase(),
      model: model,
      prompt: prompt,
      options: options,
      messages: resolvedMessages,
      createdAt: now,
      lastUsedAt: now,
    );
    final list = [
      for (final e in entries)
        if (!(e.key == key && e.prompt == prompt && e.options == options)) e,
      entry,
    ];
    return ApiCache(_evict(list, protectedQueries, maxEntries, maxBytes));
  }

  List<ApiCacheEntry> _evict(
    List<ApiCacheEntry> list,
    Set<String> protectedQueries,
    int maxEntries,
    int maxBytes,
  ) {
    var total = list.fold(0, (sum, e) => sum + e.approxBytes);
    if ((maxEntries <= 0 || list.length <= maxEntries) &&
        (maxBytes <= 0 || total <= maxBytes)) {
      return list;
    }
    final newestKey = list.last.key;
    final order = [for (var i = 0; i < list.length; i++) i];
    order.sort((a, b) {
      final ea = list[a];
      final eb = list[b];
      if (ea.key == newestKey && eb.key != newestKey) return 1;
      if (eb.key == newestKey && ea.key != newestKey) return -1;
      final pa = protectedQueries.contains(ea.query.toLowerCase()) ? 1 : 0;
      final pb = protectedQueries.contains(eb.query.toLowerCase()) ? 1 : 0;
      if (pa != pb) return pa.compareTo(pb);
      return ea.lastUsedAt.compareTo(eb.lastUsedAt);
    });
    final dropped = <int>{};
    for (final idx in order) {
      final overCount =
          maxEntries > 0 && (list.length - dropped.length) > maxEntries;
      final overBytes = maxBytes > 0 && total > maxBytes;
      if (!overCount && !overBytes) break;
      if (list[idx].key == newestKey && list.length - dropped.length == 1) {
        break;
      }
      dropped.add(idx);
      total -= list[idx].approxBytes;
    }
    return [
      for (var i = 0; i < list.length; i++)
        if (!dropped.contains(i)) list[i],
    ];
  }

  ApiCache remove(String key) => ApiCache([
    for (final e in entries)
      if (e.key != key) e,
  ]);

  ApiCache clear() => empty;

  factory ApiCache.fromJson(Map<String, dynamic> json) {
    final loaded = <ApiCacheEntry>[];
    for (final item in json["entries"] as List? ?? const []) {
      if (item is! Map) continue;
      final entry = ApiCacheEntry.fromJson(item.cast<String, dynamic>());
      if (entry.response.trim().isNotEmpty) loaded.add(entry);
    }
    return ApiCache(loaded);
  }

  Map<String, dynamic> toJson() {
    final sorted = [...entries]
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return {
      "format": "dictbund-api-cache",
      "version": formatVersion,
      "entries": [for (final e in sorted) e.toJson()],
    };
  }

  String encode() => const JsonEncoder.withIndent(" ").convert(toJson());

  static ApiCache decode(String text) =>
      ApiCache.fromJson((jsonDecode(text) as Map).cast<String, dynamic>());
}
