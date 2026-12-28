import "dart:async";
import "dart:convert";
import "dart:io";

import "package:dictbund/data/app_log.dart";
import "package:dictbund/data/web_config.dart";

/// Equal AI API providers (all speak OpenAI-compatible Chat Completions).
enum AiService {
  openrouter("OpenRouter", "https://openrouter.ai/api/v1/chat/completions"),
  deepseek("DeepSeek", "https://api.deepseek.com/chat/completions"),
  custom("OpenAI Compatible", "");

  const AiService(this.label, this.endpoint);
  final String label;
  final String endpoint;

  static AiService? find(String id) =>
      values.where((v) => v.name == id.toLowerCase()).firstOrNull;
}

/// Device-local credentials for one AI provider (no default model stored here;
/// each AI dictionary chooses its own model).
class AiProfile {
  final String endpoint;
  final String key;
  const AiProfile(this.endpoint, this.key);

  static bool validEndpoint(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty || u.userInfo.isNotEmpty || u.hasFragment) {
      return false;
    }
    return u.scheme == "https" ||
        (u.scheme == "http" &&
            ["localhost", "127.0.0.1", "::1"].contains(u.host));
  }

  /// Derives the OpenAI-compatible `/models` URL from a chat completions URL.
  static Uri? modelsUri(String chatEndpoint) {
    final uri = Uri.tryParse(chatEndpoint.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final path = uri.path.replaceAll(RegExp(r"/+$"), "");
    final String nextPath;
    if (path.endsWith("/chat/completions")) {
      nextPath =
          "${path.substring(0, path.length - "/chat/completions".length)}/models";
    } else if (path.endsWith("/completions")) {
      nextPath =
          "${path.substring(0, path.length - "/completions".length)}/models";
    } else if (path.endsWith("/models")) {
      nextPath = path;
    } else {
      nextPath = "$path/models";
    }
    return uri.replace(path: nextPath, query: null, fragment: null);
  }
}

/// One message in an AI API conversation.
class AiMessage {
  final String role;
  final String content;

  const AiMessage({required this.role, required this.content});
  const AiMessage.user(this.content) : role = "user";
  const AiMessage.assistant(this.content) : role = "assistant";

  bool get isUser => role == "user";
  bool get isAssistant => role == "assistant";

  factory AiMessage.fromJson(Map<String, dynamic> json) => AiMessage(
    role: (json["role"] as String? ?? "user").trim(),
    content: json["content"] as String? ?? "",
  );

  Map<String, dynamic> toJson() => {"role": role, "content": content};

  AiMessage copyWith({String? role, String? content}) =>
      AiMessage(role: role ?? this.role, content: content ?? this.content);

  @override
  bool operator ==(Object other) =>
      other is AiMessage && other.role == role && other.content == content;

  @override
  int get hashCode => Object.hash(role, content);
}

abstract interface class AiProfiles {
  Future<AiProfile?> read(AiService service);
  Future<void> save(AiService service, AiProfile? profile);
}

enum AiFailure { setup, network, response }

class ApiStatus implements Exception {
  const ApiStatus(this.code, [this.detail = ""]);
  final int code;
  final String detail;

  /// [code] is 0 when the service reported an error without a status.
  String get summary {
    if (code == 0) return detail;
    return detail.isEmpty ? "HTTP $code" : "HTTP $code · $detail";
  }

  @override
  String toString() => summary;
}

/// Resolved AI target for an API dictionary lookup.
typedef ResolvedAiTarget = ({
  AiService service,
  AiProfile profile,
  String model,
  String reasoningEffort,
  Map<String, dynamic> extraParams,
});

/// Builds the Chat Completions request body for [target], mapping the quick
/// [target.reasoningEffort] setting per provider and merging [target.extraParams]
/// while protecting reserved core keys (`model`, `messages`, `stream`).
Map<String, dynamic> buildAiChatRequestBody(
  ResolvedAiTarget target,
  List<AiMessage> messages, {
  required bool stream,
}) {
  final body = <String, dynamic>{
    "model": target.model,
    if (stream) "stream": true,
    "messages": [for (final m in messages) m.toJson()],
  };
  final effort = normalizeReasoningEffort(target.reasoningEffort);
  if (effort.isNotEmpty) {
    switch (target.service) {
      case AiService.openrouter:
        body["reasoning"] = {"effort": effort == "off" ? "none" : effort};
      case AiService.custom:
        body["reasoning_effort"] = effort == "off" ? "none" : effort;
      case AiService.deepseek:
        body["thinking"] = {"type": effort == "off" ? "disabled" : "enabled"};
    }
  }
  if (target.extraParams.isNotEmpty) {
    const reserved = {"model", "messages", "stream"};
    for (final entry in target.extraParams.entries) {
      if (!reserved.contains(entry.key)) {
        body[entry.key] = entry.value;
      }
    }
  }
  return body;
}

/// A single cancellable AI API client call (model listing, single-shot chat,
/// or SSE streaming multi-turn chat). No automatic retries on billable calls.
class AiRequest {
  AiRequest(this.profiles);
  final AiProfiles profiles;
  HttpClient? _client;
  StreamSubscription<String>? _streamSub;
  Timer? _idleTimer;
  StreamController<String>? _controller;
  bool _closed = false;

  void close() {
    _closed = true;
    _idleTimer?.cancel();
    _idleTimer = null;
    if (_streamSub != null) {
      unawaited(_streamSub?.cancel());
      _streamSub = null;
    }
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
    _client?.close(force: true);
    _client = null;
  }

  /// Resolves the provider credentials, model, and reasoning effort (for
  /// [word] when provided), or throws [AiFailure.setup] when incomplete.
  Future<ResolvedAiTarget> resolve(WebDictionaryApi api, {String? word}) async {
    final service = AiService.find(api.provider);
    if (service == null) throw AiFailure.setup;
    final profile = await profiles.read(service);
    if (profile == null || !AiProfile.validEndpoint(profile.endpoint)) {
      throw AiFailure.setup;
    }
    if (profile.key.trim().isEmpty && service != AiService.custom) {
      throw AiFailure.setup;
    }
    final model = api.model.trim();
    if (model.isEmpty || _closed) throw AiFailure.setup;
    final parsedExtra = parseApiExtraParams(api.extraParams);
    return (
      service: service,
      profile: profile,
      model: model,
      reasoningEffort: word != null
          ? api.reasoningEffortFor(word)
          : normalizeReasoningEffort(api.reasoningEffort),
      extraParams: parsedExtra ?? const <String, dynamic>{},
    );
  }

  /// Fetches available model IDs from `GET .../models`. When [verifyAuth] is
  /// true on OpenRouter, also validates the API key against `/api/v1/auth/key`
  /// because OpenRouter's `/models` endpoint is publicly readable.
  Future<List<String>> fetchModels(
    AiService service,
    AiProfile profile, {
    bool verifyAuth = false,
  }) async {
    if (!AiProfile.validEndpoint(profile.endpoint)) throw AiFailure.setup;
    final modelsUri = AiProfile.modelsUri(profile.endpoint);
    if (modelsUri == null) throw AiFailure.setup;
    try {
      if (_closed) throw AiFailure.setup;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      _client = client;

      if (verifyAuth && service == AiService.openrouter) {
        final authUri = modelsUri.replace(path: "/api/v1/auth/key");
        final authReq = await client.getUrl(authUri);
        authReq.followRedirects = false;
        if (profile.key.isNotEmpty) {
          authReq.headers.set(
            HttpHeaders.authorizationHeader,
            "Bearer ${profile.key}",
          );
        }
        final authReply = await authReq.close().timeout(
          const Duration(seconds: 20),
        );
        if (authReply.statusCode < 200 || authReply.statusCode >= 300) {
          final err = await _readApiStatus(authReply);
          AppLog.instance.warn(
            "ai",
            "Auth check failed (${service.name}): ${err.summary}",
          );
          throw err;
        }
        await authReply.drain<void>();
      }

      final req = await client.getUrl(modelsUri);
      req.followRedirects = false;
      if (profile.key.isNotEmpty) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          "Bearer ${profile.key}",
        );
      }
      final reply = await req.close().timeout(const Duration(seconds: 25));
      if (reply.statusCode < 200 || reply.statusCode >= 300) {
        final err = await _readApiStatus(reply);
        AppLog.instance.warn(
          "ai",
          "Fetch models failed (${service.name}): ${err.summary}",
        );
        throw err;
      }
      final body = await reply.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      final rawList = switch (decoded) {
        {"data": List items} => items,
        List items => items,
        _ => null,
      };
      if (rawList == null) throw AiFailure.response;
      final ids = <String>{
        for (final item in rawList)
          if (item is Map && item["id"] is String)
            (item["id"] as String).trim(),
      }..remove("");
      final sorted = ids.toList()..sort();
      return sorted;
    } on TimeoutException {
      throw AiFailure.network;
    } on IOException {
      throw AiFailure.network;
    } on FormatException {
      throw AiFailure.response;
    } finally {
      close();
    }
  }

  Future<String> lookup(WebDictionaryApi api, String word) async {
    final target = await resolve(api, word: word);
    return chatResolved(target, [AiMessage.user(api.promptFor(word))]);
  }

  Future<String> lookupResolved(ResolvedAiTarget target, String prompt) =>
      chatResolved(target, [AiMessage.user(prompt)]);

  /// Sends a non-streaming multi-turn conversation and returns the assistant text.
  Future<String> chatResolved(
    ResolvedAiTarget target,
    List<AiMessage> messages,
  ) async {
    final sw = Stopwatch()..start();
    final effortTag = target.reasoningEffort.isEmpty
        ? ""
        : ", reasoning=${target.reasoningEffort}";
    AppLog.instance.info(
      "ai",
      "Chat start (${target.service.name}/${target.model}, turns=${messages.length}$effortTag)",
    );
    try {
      if (_closed) throw AiFailure.setup;
      final reply = await _sendOnce(
        target,
        messages,
      ).timeout(const Duration(seconds: 90));
      AppLog.instance.info(
        "ai",
        "Chat ok (${target.service.name}/${target.model}, ${sw.elapsedMilliseconds}ms)",
      );
      return reply;
    } on ApiStatus catch (err) {
      AppLog.instance.warn(
        "ai",
        "Chat error (${target.service.name}/${target.model}, ${sw.elapsedMilliseconds}ms): ${err.summary}",
      );
      rethrow;
    } on TimeoutException {
      AppLog.instance.warn(
        "ai",
        "Chat timeout (${target.service.name}/${target.model}, ${sw.elapsedMilliseconds}ms)",
      );
      throw AiFailure.network;
    } on IOException catch (err) {
      AppLog.instance.warn(
        "ai",
        "Chat network error (${target.service.name}/${target.model}, ${sw.elapsedMilliseconds}ms): $err",
      );
      throw AiFailure.network;
    } on FormatException {
      AppLog.instance.warn(
        "ai",
        "Chat bad response (${target.service.name}/${target.model}, ${sw.elapsedMilliseconds}ms)",
      );
      throw AiFailure.response;
    } finally {
      close();
    }
  }

  /// Sends a streaming multi-turn conversation, yielding incremental content
  /// deltas. Calls [onThinking] once when reasoning deltas arrive before visible
  /// content. Falls back seamlessly if the endpoint replies with plain JSON.
  Stream<String> streamChatResolved(
    ResolvedAiTarget target,
    List<AiMessage> messages, {
    void Function()? onThinking,
  }) {
    final controller = StreamController<String>();
    _controller = controller;
    controller.onCancel = close;
    unawaited(
      _pumpStream(target, messages, controller, onThinking: onThinking),
    );
    return controller.stream;
  }

  Future<void> _pumpStream(
    ResolvedAiTarget target,
    List<AiMessage> messages,
    StreamController<String> controller, {
    void Function()? onThinking,
  }) async {
    final sw = Stopwatch()..start();
    final effortTag = target.reasoningEffort.isEmpty
        ? ""
        : ", reasoning=${target.reasoningEffort}";
    AppLog.instance.info(
      "ai",
      "Stream start (${target.service.name}/${target.model}, turns=${messages.length}$effortTag)",
    );
    void fail(Object err) {
      AppLog.instance.warn(
        "ai",
        "Stream error (${target.service.name}/${target.model}, ${sw.elapsedMilliseconds}ms): $err",
      );
      if (!controller.isClosed && !_closed) {
        controller.addError(err);
      }
      close();
    }

    try {
      if (_closed) {
        fail(AiFailure.setup);
        return;
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      _client = client;
      final req = await client.postUrl(Uri.parse(target.profile.endpoint));
      req.followRedirects = false;
      req.headers.contentType = ContentType.json;
      req.headers.set(
        HttpHeaders.acceptHeader,
        "text/event-stream, application/json",
      );
      if (target.profile.key.isNotEmpty) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          "Bearer ${target.profile.key}",
        );
      }
      req.add(
        utf8.encode(
          jsonEncode(buildAiChatRequestBody(target, messages, stream: true)),
        ),
      );
      final reply = await req.close().timeout(const Duration(seconds: 60));
      if (_closed) return;
      if (reply.statusCode < 200 || reply.statusCode >= 300) {
        fail(await _readApiStatus(reply));
        return;
      }

      final mime = reply.headers.contentType?.mimeType.toLowerCase() ?? "";
      if (mime == "application/json") {
        final body = await reply.transform(utf8.decoder).join();
        if (_closed) return;
        final Object? data = jsonDecode(body);
        final text = _extractMessageText(data);
        if (text.isEmpty) {
          fail(_replyError(data) ?? AiFailure.response);
          return;
        }
        if (!controller.isClosed) controller.add(text);
        close();
        return;
      }

      var yieldedAny = false;
      var notifiedThinking = false;
      var sawSseLine = false;
      final rawBuffer = StringBuffer();

      void resetIdleTimer() {
        _idleTimer?.cancel();
        _idleTimer = Timer(const Duration(seconds: 90), () {
          fail(AiFailure.network);
        });
      }

      resetIdleTimer();
      _streamSub = reply
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (_closed) return;
              resetIdleTimer();
              final trimmed = line.trim();
              if (trimmed.isEmpty || trimmed.startsWith(":")) return;
              if (trimmed.startsWith("data:")) {
                sawSseLine = true;
                final payload = trimmed.substring(5).trim();
                if (payload == "[DONE]") {
                  if (!yieldedAny) {
                    fail(AiFailure.response);
                  } else {
                    close();
                  }
                  return;
                }
                if (payload.isEmpty) return;
                try {
                  final Object? data = jsonDecode(payload);
                  // A failure halfway comes as one more event under HTTP 200.
                  if (_replyError(data) case final error?) {
                    fail(error);
                    return;
                  }
                  final delta = _extractDeltaText(data);
                  if (delta.isNotEmpty) {
                    yieldedAny = true;
                    if (!controller.isClosed) controller.add(delta);
                  } else if (!yieldedAny &&
                      !notifiedThinking &&
                      _hasReasoningDelta(data)) {
                    notifiedThinking = true;
                    onThinking?.call();
                  }
                } on FormatException {
                  fail(AiFailure.response);
                }
              } else if (!sawSseLine) {
                rawBuffer.writeln(line);
              }
            },
            onError: (Object err) {
              if (_closed) return;
              if (err is TimeoutException || err is IOException) {
                fail(AiFailure.network);
              } else if (err is FormatException) {
                fail(AiFailure.response);
              } else {
                fail(err);
              }
            },
            onDone: () {
              if (_closed) return;
              if (!sawSseLine && rawBuffer.isNotEmpty) {
                try {
                  final Object? data = jsonDecode(rawBuffer.toString());
                  if (_replyError(data) case final error?) {
                    fail(error);
                    return;
                  }
                  final text = _extractMessageText(data);
                  if (text.isNotEmpty) {
                    yieldedAny = true;
                    if (!controller.isClosed) controller.add(text);
                  }
                } on FormatException {
                  fail(AiFailure.response);
                  return;
                }
              }
              if (!yieldedAny) {
                fail(AiFailure.response);
              } else {
                close();
              }
            },
            cancelOnError: true,
          );
    } on TimeoutException {
      fail(AiFailure.network);
    } on IOException {
      fail(AiFailure.network);
    } on FormatException {
      fail(AiFailure.response);
    } catch (err) {
      fail(err);
    }
  }

  Future<String> _sendOnce(
    ResolvedAiTarget target,
    List<AiMessage> messages,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _client = client;
    final req = await client.postUrl(Uri.parse(target.profile.endpoint));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    if (target.profile.key.isNotEmpty) {
      req.headers.set(
        HttpHeaders.authorizationHeader,
        "Bearer ${target.profile.key}",
      );
    }
    req.add(
      utf8.encode(
        jsonEncode(buildAiChatRequestBody(target, messages, stream: false)),
      ),
    );
    final reply = await req.close();
    if (reply.statusCode < 200 || reply.statusCode >= 300) {
      throw await _readApiStatus(reply);
    }
    final Object? data = jsonDecode(await reply.transform(utf8.decoder).join());
    final text = _extractMessageText(data);
    if (text.trim().isEmpty) throw _replyError(data) ?? AiFailure.response;
    return text.trim();
  }

  static Future<ApiStatus> _readApiStatus(HttpClientResponse reply) async {
    try {
      final raw = await reply
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 5));
      return ApiStatus(reply.statusCode, _extractErrorDetail(raw));
    } catch (_) {
      return ApiStatus(reply.statusCode);
    }
  }

  /// The error a reply carries in its body despite a successful status.
  static Object? _replyError(Object? data) {
    if (data is! Map || data["error"] == null) return null;
    final error = data["error"];
    final code = error is Map ? error["code"] : null;
    return ApiStatus(
      code is int ? code : 0,
      _extractErrorDetail(jsonEncode(data)),
    );
  }

  static String _extractErrorDetail(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return "";
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final err = decoded["error"];
        if (err is Map) {
          final msg = (err["message"] as Object?)?.toString().trim() ?? "";
          final meta = err["metadata"];
          final rawMeta = meta is Map
              ? (meta["raw"] as Object?)?.toString().trim() ?? ""
              : "";
          if (msg.isNotEmpty && rawMeta.isNotEmpty && !msg.contains(rawMeta)) {
            return _clipDetail("$msg ($rawMeta)");
          }
          if (msg.isNotEmpty) return _clipDetail(msg);
          if (rawMeta.isNotEmpty) return _clipDetail(rawMeta);
        } else if (err is String && err.trim().isNotEmpty) {
          return _clipDetail(err);
        }
        for (final key in const ["message", "detail"]) {
          final v = (decoded[key] as Object?)?.toString().trim() ?? "";
          if (v.isNotEmpty) return _clipDetail(v);
        }
      }
    } on FormatException {
      // Non-JSON body (e.g. Cloudflare / proxy HTML page).
    }
    final title = RegExp(
      r"<title[^>]*>([^<]+)</title>",
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (title != null) {
      return _clipDetail(title.group(1) ?? "");
    }
    if (trimmed.startsWith("<")) return "";
    return _clipDetail(trimmed);
  }

  static String _clipDetail(String text) {
    final compact = text.replaceAll(RegExp(r"\s+"), " ").trim();
    if (compact.length <= 200) return compact;
    return "${compact.substring(0, 200)}…";
  }

  static String _extractMessageText(Object? data) => switch (data) {
    {"choices": [{"message": {"content": String s}}, ...]} => s,
    _ => "",
  };

  static String _extractDeltaText(Object? data) => switch (data) {
    {"choices": [{"delta": {"content": String s}}, ...]} => s,
    {"choices": [{"message": {"content": String s}}, ...]} => s,
    _ => "",
  };

  static bool _hasReasoningDelta(Object? data) {
    if (data is! Map) return false;
    final choices = data["choices"];
    if (choices is! List || choices.isEmpty) return false;
    final first = choices.first;
    if (first is! Map) return false;
    final delta = first["delta"];
    if (delta is! Map) return false;
    for (final key in const [
      "reasoning",
      "reasoning_content",
      "reasoning_details",
    ]) {
      final value = delta[key];
      if (value is String && value.isNotEmpty) return true;
      if (value is List && value.isNotEmpty) return true;
      if (value is Map && value.isNotEmpty) return true;
    }
    return false;
  }
}
