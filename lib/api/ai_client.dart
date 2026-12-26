import "dart:async";
import "dart:convert";
import "dart:io";

import "package:dictbund/data/web_config.dart";

enum AiService {
  openai("OpenAI", "https://api.openai.com/v1/chat/completions"),
  deepseek("DeepSeek", "https://api.deepseek.com/chat/completions"),
  gemini(
    "Gemini",
    "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
  ),
  anthropic("Anthropic", "https://api.anthropic.com/v1/messages"),
  ollama("Ollama", "http://localhost:11434/v1/chat/completions"),
  custom("OpenAI Compatible", "");

  const AiService(this.label, this.endpoint);
  final String label;
  final String endpoint;
  static AiService? find(String id) =>
      values.where((v) => v.name == id.toLowerCase()).firstOrNull;
}

class AiProfile {
  final String endpoint;
  final String model;
  final String key;
  const AiProfile(this.endpoint, this.model, this.key);

  static bool validEndpoint(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty || u.userInfo.isNotEmpty || u.hasFragment) {
      return false;
    }
    return u.scheme == "https" ||
        (u.scheme == "http" &&
            ["localhost", "127.0.0.1", "::1"].contains(u.host));
  }
}

abstract interface class AiProfiles {
  Future<AiService> defaultService();
  Future<AiProfile?> read(AiService service);
  Future<void> save(
    AiService service,
    AiProfile? profile, {
    bool makeDefault = false,
  });
}

enum AiFailure { setup, network, response }

class ApiStatus implements Exception {
  const ApiStatus(this.code);
  final int code;
}

/// A single cancellable lookup. No automatic retries on billable requests.
class AiRequest {
  AiRequest(this.profiles);
  final AiProfiles profiles;
  HttpClient? _client;
  bool _closed = false;
  void close() {
    _closed = true;
    _client?.close(force: true);
  }

  Future<String> lookup(WebDictionaryApi api, String word) async {
    try {
      final service = api.provider.isEmpty
          ? await profiles.defaultService()
          : AiService.find(api.provider);
      if (service == null) throw AiFailure.setup;
      final profile = await profiles.read(service);
      if (profile == null || !AiProfile.validEndpoint(profile.endpoint)) {
        throw AiFailure.setup;
      }
      final model = api.model.trim().isEmpty ? profile.model : api.model.trim();
      if (model.isEmpty || _closed) throw AiFailure.setup;
      return await _send(
        service,
        profile,
        model,
        api.promptFor(word),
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

  Future<String> _send(
    AiService service,
    AiProfile profile,
    String model,
    String prompt,
  ) async {
    final anthropic = service == AiService.anthropic;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _client = client;
    final req = await client.postUrl(Uri.parse(profile.endpoint));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    if (anthropic) {
      req.headers.set("anthropic-version", "2023-06-01");
      req.headers.set("x-api-key", profile.key);
    } else if (profile.key.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, "Bearer ${profile.key}");
    }
    req.add(
      utf8.encode(
        jsonEncode({
          "model": model,
          if (anthropic) "max_tokens": 2048,
          "messages": [
            {"role": "user", "content": prompt},
          ],
        }),
      ),
    );
    final reply = await req.close();
    if (reply.statusCode < 200 || reply.statusCode >= 300) {
      throw ApiStatus(reply.statusCode);
    }
    final Object? data = jsonDecode(await reply.transform(utf8.decoder).join());
    final text = switch (data) {
      {"choices": [{"message": {"content": String s}}, ...]} => s,
      {"content": List blocks} when anthropic => [
        for (final b in blocks)
          if (b case {"type": "text", "text": String s}) s,
      ].join("\n"),
      _ => "",
    };
    if (text.trim().isEmpty) throw AiFailure.response;
    return text.trim();
  }
}
