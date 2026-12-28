import "dart:convert";

import "package:dictbund/api/ai_client.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";

final aiProfilesProvider = Provider<AiProfiles>((_) => SecureProfiles());

/// What this device holds for one service. Invalidate it after saving.
final aiProfileProvider = FutureProvider.autoDispose.family<AiProfile?, String>(
  (ref, id) => ref.watch(aiProfilesProvider).read(id),
  retry: (_, _) => null,
);

/// Endpoints and tokens are device-local. An imported template can only
/// select a named service, never redirect its token to another host.
class SecureProfiles implements AiProfiles {
  final _storage = const FlutterSecureStorage(
    wOptions: WindowsOptions(useBackwardCompatibility: false),
  );

  String _key(String id) => "dictbund.ai.$id";

  @override
  Future<AiProfile?> read(String id) async {
    final raw = await _storage.read(key: _key(id));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map;
      return AiProfile(
        json["endpoint"] as String? ?? AiService.find(id)?.endpoint ?? "",
        json["key"] as String? ?? "",
      );
    } catch (_) {
      // Unreadable: the same as not set, so it can be entered again.
      return null;
    }
  }

  @override
  Future<void> save(String id, AiProfile? profile) async {
    if (profile == null) {
      await _storage.delete(key: _key(id));
      return;
    }
    await _storage.write(
      key: _key(id),
      value: jsonEncode({"endpoint": profile.endpoint, "key": profile.key}),
    );
  }
}
