// Web dictionaries: online dictionary pages, AI chat pages and AI API
// dictionaries, as configured by the user. Ported from ciyue-web.

import "dart:convert";

/// Placeholder in a URL template that stands for the looked-up word.
/// Same spelling as Dictionariez, so its dictionaries import unchanged.
const webDictionaryWordPlaceholder = "<word>";

/// A lookup has no sentence context yet.
const webDictionarySentencePlaceholder = "<sentence>";

// Older libraries and Dictionariez exports can still contain the retired token.
String _readPrompt(String? value) => (value ?? "").replaceAll("<language>", "");

/// How a web dictionary that is a chat page (an AI site) gets the word:
/// the prompt is typed into the page's input box, and sent when the user
/// presses Send, or by itself when [autoSend] is on.
class WebDictionaryChat {
  /// CSS selector of the input box.
  final String inputSelector;

  /// CSS selector of the send button. Empty presses Enter in the box.
  final String submitSelector;

  /// Prompt for a word. Empty types the word itself.
  final String prompt;

  /// Prompt for a word in a sentence. Kept for export; lookups carry no
  /// sentence yet.
  final String promptWithContext;

  /// Prompt for a phrase or sentence. Empty uses [prompt].
  final String translationPrompt;

  /// The input box is a rich editor (contenteditable) rather than a
  /// textarea. Detected on the page as well, so this is only a hint.
  final bool richEditor;

  /// Retained for import/export compatibility; AI chat pages always auto-send.
  final bool autoSend;

  const WebDictionaryChat({
    required this.inputSelector,
    this.submitSelector = "",
    this.prompt = "",
    this.promptWithContext = "",
    this.translationPrompt = "",
    this.richEditor = false,
    this.autoSend = true,
  });

  factory WebDictionaryChat.fromJson(Map<String, dynamic> json) {
    return WebDictionaryChat(
      inputSelector: json["input"] as String? ?? "",
      submitSelector: json["submit"] as String? ?? "",
      prompt: _readPrompt(json["prompt"] as String?),
      promptWithContext: _readPrompt(json["promptWithContext"] as String?),
      translationPrompt: _readPrompt(json["translationPrompt"] as String?),
      richEditor: json["richEditor"] as bool? ?? false,
      autoSend: json["autoSend"] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    "input": inputSelector,
    "submit": submitSelector,
    "prompt": prompt,
    "promptWithContext": promptWithContext,
    "translationPrompt": translationPrompt,
    "richEditor": richEditor,
    "autoSend": autoSend,
  };

  WebDictionaryChat copyWith({
    String? inputSelector,
    String? submitSelector,
    String? prompt,
    String? promptWithContext,
    String? translationPrompt,
    bool? richEditor,
    bool? autoSend,
  }) {
    return WebDictionaryChat(
      inputSelector: inputSelector ?? this.inputSelector,
      submitSelector: submitSelector ?? this.submitSelector,
      prompt: prompt ?? this.prompt,
      promptWithContext: promptWithContext ?? this.promptWithContext,
      translationPrompt: translationPrompt ?? this.translationPrompt,
      richEditor: richEditor ?? this.richEditor,
      autoSend: autoSend ?? this.autoSend,
    );
  }

  /// A query with internal whitespace uses [translationPrompt] when set.
  String promptFor(String word) => fillWebDictionaryPrompt(
    word,
    prompt: prompt,
    sentencePrompt: translationPrompt,
  );

  @override
  bool operator ==(Object other) =>
      other is WebDictionaryChat &&
      other.inputSelector == inputSelector &&
      other.submitSelector == submitSelector &&
      other.prompt == prompt &&
      other.promptWithContext == promptWithContext &&
      other.translationPrompt == translationPrompt &&
      other.richEditor == richEditor &&
      other.autoSend == autoSend;

  @override
  int get hashCode => Object.hash(
    inputSelector,
    submitSelector,
    prompt,
    promptWithContext,
    translationPrompt,
    richEditor,
    autoSend,
  );
}

/// The prompt for [word]: [sentencePrompt] when the text reads as a
/// sentence and there is one, else [prompt], with the placeholders filled.
/// An empty template gives the text itself.
String fillWebDictionaryPrompt(
  String word, {
  required String prompt,
  required String sentencePrompt,
}) {
  final text = word.trim().replaceAll(RegExp(r"\s+"), " ");
  final template =
      isWebDictionarySentence(text) && sentencePrompt.trim().isNotEmpty
      ? sentencePrompt
      : prompt;
  if (template.trim().isEmpty) return text;
  return template
      .replaceAll(webDictionaryWordPlaceholder, text)
      .replaceAll(webDictionarySentencePlaceholder, "");
}

/// Supported quick reasoning-effort values on [WebDictionaryApi].
/// Empty string (`""`) omits the parameter and follows the model default.
const apiReasoningEffortValues = ["", "off", "low", "medium", "high"];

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
/// every API dictionary that uses that service; a dictionary only picks
/// the service, optionally another model, and its prompts.
class WebDictionaryApi {
  /// AI settings provider id (`openai`, `deepseek`, …). Empty follows the
  /// provider chosen in AI settings.
  final String provider;

  /// Model id. Empty uses the model saved for the provider.
  final String model;

  /// Prompt for a word; `<word>` becomes the looked-up text.
  final String prompt;

  /// Prompt for a phrase or sentence. Empty uses [prompt].
  final String translationPrompt;

  /// Wait for a press before asking, instead of asking on every lookup.
  final bool manual;

  /// Quick reasoning-effort preset for word lookups: `""` (default), `"off"`,
  /// `"low"`, `"medium"`, or `"high"`.
  final String reasoningEffort;

  /// Quick reasoning-effort preset for sentence/phrase lookups: `""` (default),
  /// `"off"`, `"low"`, `"medium"`, or `"high"`.
  final String sentenceReasoningEffort;

  /// Optional JSON object merged into the Chat Completions request body
  /// (e.g. `{"provider": {"sort": "latency"}}`).
  final String extraParams;

  const WebDictionaryApi({
    this.provider = "",
    this.model = "",
    this.prompt = "",
    this.translationPrompt = "",
    this.manual = false,
    this.reasoningEffort = "",
    this.sentenceReasoningEffort = "",
    this.extraParams = "",
  });

  factory WebDictionaryApi.fromJson(Map<String, dynamic> json) {
    return WebDictionaryApi(
      provider: json["provider"] as String? ?? "",
      model: json["model"] as String? ?? "",
      prompt: _readPrompt(json["prompt"] as String?),
      translationPrompt: _readPrompt(json["translationPrompt"] as String?),
      manual: json["manual"] as bool? ?? false,
      reasoningEffort: normalizeReasoningEffort(
        json["reasoningEffort"] as String?,
      ),
      sentenceReasoningEffort: normalizeReasoningEffort(
        json["sentenceReasoningEffort"] as String?,
      ),
      extraParams: json["extraParams"] as String? ?? "",
    );
  }

  Map<String, dynamic> toJson() => {
    "provider": provider,
    "model": model,
    "prompt": prompt,
    "translationPrompt": translationPrompt,
    "manual": manual,
    if (reasoningEffort.isNotEmpty) "reasoningEffort": reasoningEffort,
    if (sentenceReasoningEffort.isNotEmpty)
      "sentenceReasoningEffort": sentenceReasoningEffort,
    if (extraParams.trim().isNotEmpty) "extraParams": extraParams,
  };

  WebDictionaryApi copyWith({
    String? provider,
    String? model,
    String? prompt,
    String? translationPrompt,
    bool? manual,
    String? reasoningEffort,
    String? sentenceReasoningEffort,
    String? extraParams,
  }) {
    return WebDictionaryApi(
      provider: provider ?? this.provider,
      model: model ?? this.model,
      prompt: prompt ?? this.prompt,
      translationPrompt: translationPrompt ?? this.translationPrompt,
      manual: manual ?? this.manual,
      reasoningEffort: reasoningEffort != null
          ? normalizeReasoningEffort(reasoningEffort)
          : this.reasoningEffort,
      sentenceReasoningEffort: sentenceReasoningEffort != null
          ? normalizeReasoningEffort(sentenceReasoningEffort)
          : this.sentenceReasoningEffort,
      extraParams: extraParams ?? this.extraParams,
    );
  }

  /// Reasoning effort applied for [word]: [sentenceReasoningEffort] when
  /// [word] reads as a sentence/phrase, otherwise [reasoningEffort].
  String reasoningEffortFor(String word) {
    final text = word.trim().replaceAll(RegExp(r"\s+"), " ");
    return isWebDictionarySentence(text)
        ? normalizeReasoningEffort(sentenceReasoningEffort)
        : normalizeReasoningEffort(reasoningEffort);
  }

  /// Canonical signature of reasoning effort (for [word]) and [extraParams]
  /// used to scope cache keys. Returns `""` when both are default/empty so
  /// legacy cache entries still hit.
  String cacheOptionsSignatureFor(String word) {
    final effort = reasoningEffortFor(word);
    final parsed = parseApiExtraParams(extraParams);
    final hasExtra = parsed != null && parsed.isNotEmpty;
    if (effort.isEmpty && !hasExtra) return "";
    return jsonEncode({
      if (effort.isNotEmpty) "r": effort,
      if (hasExtra) "e": _canonicalizeJson(parsed),
    });
  }

  String promptFor(String word) => fillWebDictionaryPrompt(
    word,
    prompt: prompt,
    sentencePrompt: translationPrompt,
  );

  @override
  bool operator ==(Object other) =>
      other is WebDictionaryApi &&
      other.provider == provider &&
      other.model == model &&
      other.prompt == prompt &&
      other.translationPrompt == translationPrompt &&
      other.manual == manual &&
      other.reasoningEffort == reasoningEffort &&
      other.sentenceReasoningEffort == sentenceReasoningEffort &&
      other.extraParams == extraParams;

  @override
  int get hashCode => Object.hash(
    provider,
    model,
    prompt,
    translationPrompt,
    manual,
    reasoningEffort,
    sentenceReasoningEffort,
    extraParams,
  );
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

  /// Let the WebView darken pages that have no dark theme of their own
  /// while the app is dark.
  final bool autoDarkMode;

  /// Set when the page is a chat (an AI site) that gets the word typed
  /// into it. Its URL then needs no [webDictionaryWordPlaceholder].
  final WebDictionaryChat? chat;

  /// Set when the dictionary asks an AI API. It then has no page at all.
  final WebDictionaryApi? api;

  /// Dictionaries with the same non-empty [site] are entries on one site
  /// or service, each with its own prompts. Saving one copies the shared
  /// settings (see [withSharedFrom]) to the others.
  final String site;

  /// Retained for import/export compatibility. The lookup page switch
  /// now applies uniformly to all dictionaries, including chat pages.
  final bool lemma;

  const WebDictionaryConfig({
    required this.urlTemplate,
    this.css = "",
    this.adBlock = true,
    this.autoDarkMode = true,
    this.chat,
    this.api,
    this.site = "",
    this.lemma = true,
  });

  bool get isChat => chat != null;

  bool get isApi => api != null;

  /// This entry with the site settings of [source] and its own prompts:
  /// the address, CSS, switches and selectors for a chat page, the
  /// service and model for an API.
  WebDictionaryConfig withSharedFrom(WebDictionaryConfig source) {
    final ownChat = chat;
    final sourceChat = source.chat;
    final ownApi = api;
    final sourceApi = source.api;
    return copyWith(
      urlTemplate: source.urlTemplate,
      css: source.css,
      adBlock: source.adBlock,
      autoDarkMode: source.autoDarkMode,
      chat: () => ownChat != null && sourceChat != null
          ? ownChat.copyWith(
              inputSelector: sourceChat.inputSelector,
              submitSelector: sourceChat.submitSelector,
              richEditor: sourceChat.richEditor,
            )
          : ownChat,
      api: () => ownApi != null && sourceApi != null
          ? ownApi.copyWith(
              provider: sourceApi.provider,
              model: sourceApi.model,
            )
          : ownApi,
    );
  }

  factory WebDictionaryConfig.fromJson(Map<String, dynamic> json) {
    return WebDictionaryConfig(
      urlTemplate: json["url"] as String? ?? "",
      css: json["css"] as String? ?? "",
      adBlock: json["adBlock"] as bool? ?? true,
      autoDarkMode: json["autoDarkMode"] as bool? ?? true,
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
      site: json["site"] as String? ?? "",
      lemma: json["lemma"] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    "url": urlTemplate,
    "css": css,
    "adBlock": adBlock,
    "autoDarkMode": autoDarkMode,
    if (chat != null) "chat": chat!.toJson(),
    if (api != null) "api": api!.toJson(),
    if (site.isNotEmpty) "site": site,
    if (!lemma) "lemma": false,
  };

  WebDictionaryConfig copyWith({
    String? urlTemplate,
    String? css,
    bool? adBlock,
    bool? autoDarkMode,
    WebDictionaryChat? Function()? chat,
    WebDictionaryApi? Function()? api,
    String? site,
    bool? lemma,
  }) {
    return WebDictionaryConfig(
      urlTemplate: urlTemplate ?? this.urlTemplate,
      css: css ?? this.css,
      adBlock: adBlock ?? this.adBlock,
      autoDarkMode: autoDarkMode ?? this.autoDarkMode,
      chat: chat != null ? chat() : this.chat,
      api: api != null ? api() : this.api,
      site: site ?? this.site,
      lemma: lemma ?? this.lemma,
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
      other.autoDarkMode == autoDarkMode &&
      other.chat == chat &&
      other.api == api &&
      other.site == site &&
      other.lemma == lemma;

  @override
  int get hashCode => Object.hash(
    urlTemplate,
    css,
    adBlock,
    autoDarkMode,
    chat,
    api,
    site,
    lemma,
  );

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

/// One dictionary read from a Dictionariez export.
typedef ImportedWebDictionary = ({String name, WebDictionaryConfig config});

class WebDictionaryImportResult {
  final List<ImportedWebDictionary> dictionaries;

  /// Chat dictionaries read; they are in [dictionaries] too.
  final int chatCount;

  /// API dictionaries read (`dictbundApi`, or `ciyueApi` from ciyue-web); they are in
  /// [dictionaries] too.
  final int apiCount;

  /// Entries with no name or no usable URL.
  final int skippedInvalid;

  const WebDictionaryImportResult({
    required this.dictionaries,
    this.chatCount = 0,
    this.apiCount = 0,
    this.skippedInvalid = 0,
  });
}

/// Reads dictionaries in the Dictionariez format: one object or a list of
/// objects with `dictName`, `windowUrl`, `css`,
/// `noAdBlocker` and `noAutoDarkMode`. An object holding such a list under
/// `dicts` or `allDicts` works too. Entries with `inputSelector` or a
/// prompt are chat dictionaries, read with `submitButtonSelector`,
/// `prompt` (or the older `chatgptPrompt`), `promptWithContext`,
/// `translationPrompt` and `isRichEditor`.
///
/// Throws [FormatException] when [text] is not JSON of that shape.
WebDictionaryImportResult parseDictionariezJson(String text) {
  final decoded = jsonDecode(text.trim());
  final List<dynamic> items;
  if (decoded is List) {
    items = decoded;
  } else if (decoded is Map<String, dynamic>) {
    final nested = decoded["dicts"] ?? decoded["allDicts"];
    items = nested is List ? nested : [decoded];
  } else {
    throw const FormatException("Expected a JSON object or list");
  }

  final dictionaries = <ImportedWebDictionary>[];
  var chatCount = 0;
  var apiCount = 0;
  var skippedInvalid = 0;
  for (final item in items) {
    if (item is! Map) {
      skippedInvalid++;
      continue;
    }
    final map = item.cast<String, dynamic>();
    String text(String key) => (map[key] as Object?)?.toString() ?? "";
    final name = text("dictName").trim();
    final url = text("windowUrl").trim();
    final inputSelector = text("inputSelector").trim();
    final apiJson = map["dictbundApi"] ?? map["ciyueApi"];
    if (apiJson is Map) {
      if (name.isEmpty) {
        skippedInvalid++;
        continue;
      }
      apiCount++;
      dictionaries.add((
        name: name,
        config: WebDictionaryConfig(
          urlTemplate: "",
          api: WebDictionaryApi.fromJson(apiJson.cast<String, dynamic>()),
        ),
      ));
      continue;
    }
    final isChat =
        inputSelector.isNotEmpty ||
        map["prompt"] != null ||
        map["chatgptPrompt"] != null;
    final config = WebDictionaryConfig(
      urlTemplate: url,
      css: text("css"),
      adBlock: map["noAdBlocker"] != true,
      autoDarkMode: map["noAutoDarkMode"] != true,
      // DictBund's own key (ciyue-web wrote ciyueNoLemma); Dictionariez
      // has no lemma service.
      lemma: map["dictbundNoLemma"] != true && map["ciyueNoLemma"] != true,
      chat: isChat
          ? WebDictionaryChat(
              inputSelector: inputSelector,
              submitSelector: text("submitButtonSelector").trim(),
              prompt: _readPrompt(
                text("prompt").isNotEmpty
                    ? text("prompt")
                    : text("chatgptPrompt"),
              ),
              promptWithContext: _readPrompt(text("promptWithContext")),
              translationPrompt: _readPrompt(text("translationPrompt")),
              richEditor: map["isRichEditor"] == true,
              autoSend: map["autoSend"] == true,
            )
          : null,
    );
    if (name.isEmpty || config.problem != null) {
      skippedInvalid++;
      continue;
    }
    if (isChat) chatCount++;
    dictionaries.add((name: name, config: config));
  }
  return WebDictionaryImportResult(
    dictionaries: dictionaries,
    chatCount: chatCount,
    apiCount: apiCount,
    skippedInvalid: skippedInvalid,
  );
}

/// Turns [dictionaries] back into Dictionariez JSON, so a list can be
/// moved between devices or back into the browser extension.
String exportDictionariezJson(List<ImportedWebDictionary> dictionaries) {
  return const JsonEncoder.withIndent("  ").convert([
    for (final dict in dictionaries)
      {
        "dictName": dict.name,
        // API dictionaries are DictBund's own; Dictionariez skips them.
        if (dict.config.api != null)
          "dictbundApi": dict.config.api!.toJson()
        else
          "windowUrl": dict.config.urlTemplate,
        if (dict.config.css.isNotEmpty) "css": dict.config.css,
        if (!dict.config.adBlock) "noAdBlocker": true,
        if (!dict.config.autoDarkMode) "noAutoDarkMode": true,
        if (!dict.config.lemma) "dictbundNoLemma": true,
        ...?_chatExport(dict.config.chat),
      },
  ]);
}

Map<String, Object>? _chatExport(WebDictionaryChat? chat) {
  if (chat == null) return null;
  return {
    "inputSelector": chat.inputSelector,
    if (chat.submitSelector.isNotEmpty)
      "submitButtonSelector": chat.submitSelector,
    if (chat.prompt.isNotEmpty) "prompt": chat.prompt,
    if (chat.promptWithContext.isNotEmpty)
      "promptWithContext": chat.promptWithContext,
    if (chat.translationPrompt.isNotEmpty)
      "translationPrompt": chat.translationPrompt,
    if (chat.richEditor) "isRichEditor": true,
    if (chat.autoSend) "autoSend": true,
  };
}
