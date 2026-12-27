import "dart:async";
import "dart:convert";
import "dart:io";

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
  const ApiStatus(this.code);
  final int code;
}

/// Resolved AI target `(service, profile, model)` for an API dictionary lookup.
typedef ResolvedAiTarget = ({
  AiService service,
  AiProfile profile,
  String model,
});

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

  /// Resolves the provider credentials and dictionary model, or throws
  /// [AiFailure.setup] when incomplete.
  Future<ResolvedAiTarget> resolve(WebDictionaryApi api) async {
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
    return (service: service, profile: profile, model: model);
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
        await authReply.drain<void>();
        if (authReply.statusCode < 200 || authReply.statusCode >= 300) {
          throw ApiStatus(authReply.statusCode);
        }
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
        throw ApiStatus(reply.statusCode);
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
    final target = await resolve(api);
    return chatResolved(target, [AiMessage.user(api.promptFor(word))]);
  }

  Future<String> lookupResolved(ResolvedAiTarget target, String prompt) =>
      chatResolved(target, [AiMessage.user(prompt)]);

  /// Sends a non-streaming multi-turn conversation and returns the assistant text.
  Future<String> chatResolved(
    ResolvedAiTarget target,
    List<AiMessage> messages,
  ) async {
    try {
      if (_closed) throw AiFailure.setup;
      return await _sendOnce(
        target.profile,
        target.model,
        messages,
      ).timeout(const Duration(seconds: 90));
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

  /// Sends a streaming multi-turn conversation, yielding incremental content
  /// deltas. Falls back seamlessly if the endpoint replies with plain JSON.
  Stream<String> streamChatResolved(
    ResolvedAiTarget target,
    List<AiMessage> messages,
  ) {
    final controller = StreamController<String>();
    _controller = controller;
    controller.onCancel = close;
    unawaited(_pumpStream(target, messages, controller));
    return controller.stream;
  }

  Future<void> _pumpStream(
    ResolvedAiTarget target,
    List<AiMessage> messages,
    StreamController<String> controller,
  ) async {
    void fail(Object err) {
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
          jsonEncode({
            "model": target.model,
            "stream": true,
            "messages": [for (final m in messages) m.toJson()],
          }),
        ),
      );
      final reply = await req.close().timeout(const Duration(seconds: 60));
      if (_closed) return;
      if (reply.statusCode < 200 || reply.statusCode >= 300) {
        fail(ApiStatus(reply.statusCode));
        return;
      }

      final mime = reply.headers.contentType?.mimeType.toLowerCase() ?? "";
      if (mime == "application/json") {
        final body = await reply.transform(utf8.decoder).join();
        if (_closed) return;
        final text = _extractMessageText(jsonDecode(body));
        if (text.isEmpty) {
          fail(AiFailure.response);
          return;
        }
        if (!controller.isClosed) controller.add(text);
        close();
        return;
      }

      var yieldedAny = false;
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
                  final delta = _extractDeltaText(data);
                  if (delta.isNotEmpty) {
                    yieldedAny = true;
                    if (!controller.isClosed) controller.add(delta);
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
                  final text = _extractMessageText(
                    jsonDecode(rawBuffer.toString()),
                  );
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
    AiProfile profile,
    String model,
    List<AiMessage> messages,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _client = client;
    final req = await client.postUrl(Uri.parse(profile.endpoint));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    if (profile.key.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, "Bearer ${profile.key}");
    }
    req.add(
      utf8.encode(
        jsonEncode({
          "model": model,
          "messages": [for (final m in messages) m.toJson()],
        }),
      ),
    );
    final reply = await req.close();
    if (reply.statusCode < 200 || reply.statusCode >= 300) {
      throw ApiStatus(reply.statusCode);
    }
    final Object? data = jsonDecode(await reply.transform(utf8.decoder).join());
    final text = _extractMessageText(data);
    if (text.trim().isEmpty) throw AiFailure.response;
    return text.trim();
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
}
