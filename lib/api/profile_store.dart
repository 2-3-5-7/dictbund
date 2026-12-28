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

  String _id(AiService service) => "dictbund.ai.${service.name}";

  @override
  Future<AiProfile?> read(AiService service) async {
    final raw = await _storage.read(key: _id(service));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map;
      return AiProfile(
        json["endpoint"] as String? ?? service.endpoint,
        json["key"] as String? ?? "",
      );
    } catch (_) {
      // Unreadable: the same as not set, so it can be entered again.
      return null;
    }
  }

  @override
  Future<void> save(AiService service, AiProfile? profile) async {
    if (profile == null) {
      await _storage.delete(key: _id(service));
      return;
    }
    await _storage.write(
      key: _id(service),
      value: jsonEncode({"endpoint": profile.endpoint, "key": profile.key}),
    );
  }
}
