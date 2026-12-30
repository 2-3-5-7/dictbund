// Web dictionaries: online dictionary pages, AI chat pages and AI API
// dictionaries, as configured by the user.

import "dart:convert";

/// Placeholder in a URL template that stands for the looked-up word.
const webDictionaryWordPlaceholder = "<word>";

/// A question AI dictionaries can ask. Several share one, and each keeps only
/// its [id], so editing it here changes them all.
class PromptTemplate {
  final String id;
  final String name;

  /// `<word>` becomes the looked-up text.
  final String text;

  const PromptTemplate({required this.id, this.name = "", this.text = ""});

  factory PromptTemplate.fromJson(Map<String, dynamic> json) => PromptTemplate(
    id: json["id"] as String,
    name: json["name"] as String? ?? "",
    text: json["text"] as String? ?? "",
  );

  Map<String, dynamic> toJson() => {"id": id, "name": name, "text": text};

  /// [text] with the placeholder filled in for [query]. Without a placeholder
  /// the looked-up text follows on a line of its own.
  String fill(String query) {
    final word = query.trim().replaceAll(RegExp(r"\s+"), " ");
    if (text.trim().isEmpty) return word;
    return text.contains(webDictionaryWordPlaceholder)
        ? text.replaceAll(webDictionaryWordPlaceholder, word)
        : "${text.trimRight()}\n$word";
  }

  @override
  bool operator ==(Object other) =>
      other is PromptTemplate &&
      other.id == id &&
      other.name == name &&
      other.text == text;

  @override
  int get hashCode => Object.hash(id, name, text);
}

/// How a web dictionary that is a chat page (an AI site) gets the word:
/// the prompt is typed into the page's input box and sent.
class WebDictionaryChat {
  /// CSS selector of the input box.
  final String inputSelector;

  /// CSS selector of the send button. Empty presses Enter in the box.
  final String submitSelector;

  /// Id of a [PromptTemplate] in the library.
  final String prompt;

  /// The input box is a rich editor (contenteditable) rather than a
  /// textarea. Detected on the page as well, so this is only a hint.
  final bool richEditor;

  const WebDictionaryChat({
    required this.inputSelector,
    this.submitSelector = "",
    this.prompt = "",
    this.richEditor = false,
  });

  factory WebDictionaryChat.fromJson(Map<String, dynamic> json) {
    return WebDictionaryChat(
      inputSelector: json["input"] as String? ?? "",
      submitSelector: json["submit"] as String? ?? "",
      prompt: json["prompt"] as String? ?? "",
      richEditor: json["richEditor"] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    "input": inputSelector,
    "submit": submitSelector,
    "prompt": prompt,
    "richEditor": richEditor,
  };

  WebDictionaryChat copyWith({
    String? inputSelector,
    String? submitSelector,
    String? prompt,
    bool? richEditor,
  }) {
    return WebDictionaryChat(
      inputSelector: inputSelector ?? this.inputSelector,
      submitSelector: submitSelector ?? this.submitSelector,
      prompt: prompt ?? this.prompt,
      richEditor: richEditor ?? this.richEditor,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WebDictionaryChat &&
      other.inputSelector == inputSelector &&
      other.submitSelector == submitSelector &&
      other.prompt == prompt &&
      other.richEditor == richEditor;

  @override
  int get hashCode =>
      Object.hash(inputSelector, submitSelector, prompt, richEditor);
}

/// Supported quick reasoning-effort values on [WebDictionaryApi].
/// Empty string (`""`) omits the parameter and follows the model default.
const apiReasoningEffortValues = [
  "",
  "off",
  "minimal",
  "low",
  "medium",
  "high",
  "xhigh",
];

/// Normalizes a stored reasoning-effort setting to a supported value.
String normalizeReasoningEffort(String? value) {
  final normalized = (value ?? "").trim().toLowerCase();
  return apiReasoningEffortValues.contains(normalized) ? normalized : "";
}

/// Parses [raw] as a JSON object (`{...}`) of extra Chat Completions fields.
/// Returns an empty map when [raw] is blank, or `null` when invalid or not a
/// JSON object.
Map<String, dynamic>? parseApiExtraParams(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const {};
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
    return null;
  } on FormatException {
    return null;
  }
}

Object? _canonicalizeJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: _canonicalizeJson(value[k])};
  }
  if (value is List) {
    return [for (final item in value) _canonicalizeJson(item)];
  }
  return value;
}

/// A dictionary answered by an AI API instead of a page. The service, its
/// key and its address are set once in the AI settings and shared by
/// every API dictionary that uses that service; a dictionary picks the
/// service, the model and a prompt template.
class WebDictionaryApi {
  /// Id of an `AiConnection` in the library.
  final String provider;

  /// Model id. Required; there is no default model.
  final String model;

  /// Id of a [PromptTemplate] in the library.
  final String prompt;

  /// One of [apiReasoningEffortValues].
  final String reasoningEffort;

  /// Optional JSON object merged into the Chat Completions request body
  /// (e.g. `{"provider": {"sort": "latency"}}`).
  final String extraParams;

  const WebDictionaryApi({
    this.provider = "",
    this.model = "",
    this.prompt = "",
    this.reasoningEffort = "",
    this.extraParams = "",
  });

  factory WebDictionaryApi.fromJson(Map<String, dynamic> json) {
    return WebDictionaryApi(
      provider: json["provider"] as String? ?? "",
      model: json["model"] as String? ?? "",
      prompt: json["prompt"] as String? ?? "",
      reasoningEffort: normalizeReasoningEffort(
        json["reasoningEffort"] as String?,
      ),
      extraParams: json["extraParams"] as String? ?? "",
    );
  }

  Map<String, dynamic> toJson() => {
    "provider": provider,
    "model": model,
    "prompt": prompt,
    if (reasoningEffort.isNotEmpty) "reasoningEffort": reasoningEffort,
    if (extraParams.trim().isNotEmpty) "extraParams": extraParams,
  };

  WebDictionaryApi copyWith({
    String? provider,
    String? model,
    String? prompt,
    String? reasoningEffort,
    String? extraParams,
  }) {
    return WebDictionaryApi(
      provider: provider ?? this.provider,
      model: model ?? this.model,
      prompt: prompt ?? this.prompt,
      reasoningEffort: reasoningEffort != null
          ? normalizeReasoningEffort(reasoningEffort)
          : this.reasoningEffort,
      extraParams: extraParams ?? this.extraParams,
    );
  }

  /// Canonical signature of [reasoningEffort] and [extraParams], used to
  /// scope cache keys. `""` when both are default/empty.
  String get cacheOptionsSignature {
    final effort = normalizeReasoningEffort(reasoningEffort);
    final parsed = parseApiExtraParams(extraParams);
    final hasExtra = parsed != null && parsed.isNotEmpty;
    if (effort.isEmpty && !hasExtra) return "";
    return jsonEncode({
      if (effort.isNotEmpty) "r": effort,
      if (hasExtra) "e": _canonicalizeJson(parsed),
    });
  }

  @override
  bool operator ==(Object other) =>
      other is WebDictionaryApi &&
      other.provider == provider &&
      other.model == model &&
      other.prompt == prompt &&
      other.reasoningEffort == reasoningEffort &&
      other.extraParams == extraParams;

  @override
  int get hashCode =>
      Object.hash(provider, model, prompt, reasoningEffort, extraParams);
}

/// Only internal whitespace separates a phrase from a single word.
bool isWebDictionarySentence(String text) =>
    RegExp(r"\s").hasMatch(text.trim());

/// The settings of one web dictionary; its name lives on the dictionary.
class WebDictionaryConfig {
  /// URL with [webDictionaryWordPlaceholder] where the word goes, e.g.
  /// `https://www.ldoceonline.com/dictionary/<word>`.
  final String urlTemplate;

  /// CSS injected into the page, typically to hide headers and banners.
  final String css;

  /// Hide and block common ad elements and ad networks.
  final bool adBlock;

  /// Set when the page is a chat (an AI site) that gets the word typed
  /// into it. Its URL then needs no [webDictionaryWordPlaceholder].
  final WebDictionaryChat? chat;

  /// Set when the dictionary asks an AI API. It then has no page at all.
  final WebDictionaryApi? api;

  const WebDictionaryConfig({
    required this.urlTemplate,
    this.css = "",
    this.adBlock = true,
    this.chat,
    this.api,
  });

  bool get isChat => chat != null;

  bool get isApi => api != null;

  /// Id of the [PromptTemplate] an AI dictionary asks with, else null.
  String? get prompt => api?.prompt ?? chat?.prompt;

  factory WebDictionaryConfig.fromJson(Map<String, dynamic> json) {
    return WebDictionaryConfig(
      urlTemplate: json["url"] as String? ?? "",
      css: json["css"] as String? ?? "",
      adBlock: json["adBlock"] as bool? ?? true,
      chat: json["chat"] is Map
          ? WebDictionaryChat.fromJson(
              (json["chat"] as Map).cast<String, dynamic>(),
            )
          : null,
      api: json["api"] is Map
          ? WebDictionaryApi.fromJson(
              (json["api"] as Map).cast<String, dynamic>(),
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    "url": urlTemplate,
    "css": css,
    "adBlock": adBlock,
    if (chat != null) "chat": chat!.toJson(),
    if (api != null) "api": api!.toJson(),
  };

  WebDictionaryConfig copyWith({
    String? urlTemplate,
    String? css,
    bool? adBlock,
    WebDictionaryChat? Function()? chat,
    WebDictionaryApi? Function()? api,
  }) {
    return WebDictionaryConfig(
      urlTemplate: urlTemplate ?? this.urlTemplate,
      css: css ?? this.css,
      adBlock: adBlock ?? this.adBlock,
      chat: chat != null ? chat() : this.chat,
      api: api != null ? api() : this.api,
    );
  }

  /// Trim and collapse whitespace before encoding the query.
  String urlFor(String word) => urlTemplate.replaceAll(
    webDictionaryWordPlaceholder,
    Uri.encodeComponent(word.trim().replaceAll(RegExp(r"\s+"), " ")),
  );

  @override
  bool operator ==(Object other) =>
      other is WebDictionaryConfig &&
      other.urlTemplate == urlTemplate &&
      other.css == css &&
      other.adBlock == adBlock &&
      other.chat == chat &&
      other.api == api;

  @override
  int get hashCode => Object.hash(urlTemplate, css, adBlock, chat, api);

  /// Why this config cannot be saved, or null when it can.
  WebDictionaryUrlProblem? get problem {
    // An API dictionary has no page; its service is checked in AI settings.
    if (api != null) return null;
    final chat = this.chat;
    if (chat == null) return validateWebDictionaryUrl(urlTemplate);
    final urlProblem = validateWebDictionaryUrl(
      urlTemplate,
      needsPlaceholder: false,
    );
    if (urlProblem != null) return urlProblem;
    if (chat.inputSelector.trim().isEmpty) {
      return WebDictionaryUrlProblem.noInputSelector;
    }
    return null;
  }
}

/// Why a URL template cannot be used, or null when it can.
enum WebDictionaryUrlProblem { notHttp, noPlaceholder, noInputSelector }

/// Checks a URL template. A chat page passes [needsPlaceholder] false,
/// since the word is typed into the page instead.
WebDictionaryUrlProblem? validateWebDictionaryUrl(
  String template, {
  bool needsPlaceholder = true,
}) {
  final trimmed = template.trim();
  final uri = Uri.tryParse(
    trimmed.replaceAll(webDictionaryWordPlaceholder, "word"),
  );
  if (uri == null ||
      !(uri.isScheme("http") || uri.isScheme("https")) ||
      uri.host.isEmpty) {
    return WebDictionaryUrlProblem.notHttp;
  }
  if (needsPlaceholder && !trimmed.contains(webDictionaryWordPlaceholder)) {
    return WebDictionaryUrlProblem.noPlaceholder;
  }
  return null;
}
