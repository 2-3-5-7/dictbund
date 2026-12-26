import "dart:convert";

import "package:dictbund/api/ai_client.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";

final aiProfilesProvider = Provider<AiProfiles>((_) => SecureProfiles());

/// Endpoints and tokens are device-local. An imported template can only
/// select a named service, never redirect its token to another host.
class SecureProfiles implements AiProfiles {
  final _storage = const FlutterSecureStorage(
    wOptions: WindowsOptions(useBackwardCompatibility: false),
  );
  static const _default = "dictbund.ai.default";
  String _id(AiService service) => "dictbund.ai.${service.name}";
  @override
  Future<AiService> defaultService() async =>
      AiService.find(await _storage.read(key: _default) ?? "") ??
      AiService.openai;
  @override
  Future<AiProfile?> read(AiService service) async {
    final raw = await _storage.read(key: _id(service));
    if (raw == null) return null;
    final json = jsonDecode(raw) as Map;
    return AiProfile(
      json["endpoint"] as String,
      json["model"] as String,
      json["key"] as String,
    );
  }

  @override
  Future<void> save(
    AiService service,
    AiProfile? profile, {
    bool makeDefault = false,
  }) async {
    if (profile == null) {
      await _storage.delete(key: _id(service));
      if (await defaultService() == service) {
        await _storage.delete(key: _default);
      }
      return;
    }
    await _storage.write(
      key: _id(service),
      value: jsonEncode({
        "endpoint": profile.endpoint,
        "model": profile.model,
        "key": profile.key,
      }),
    );
    if (makeDefault) await _storage.write(key: _default, value: service.name);
  }
}
