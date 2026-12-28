// The AI services the user set up. The list travels with the library, but
// only as names and kinds: where a service lives and its key stay on each
// device, so a changed library can never send a key somewhere else.

/// The kinds of AI service (all speak OpenAI-compatible Chat Completions).
/// The kind decides how options are sent and which address is suggested.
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

class AiConnection {
  final String id;

  /// Empty shows the name of [type] instead.
  final String name;
  final AiService type;

  const AiConnection({required this.id, this.name = "", required this.type});

  /// What a library without its own list has. Their ids are what
  /// dictionaries and stored keys used before services could be added.
  static const defaults = [
    AiConnection(id: "openrouter", type: AiService.openrouter),
    AiConnection(id: "deepseek", type: AiService.deepseek),
    AiConnection(id: "custom", type: AiService.custom),
  ];

  static AiConnection? find(List<AiConnection> services, String id) {
    final wanted = id.trim().toLowerCase();
    return services.where((s) => s.id == wanted).firstOrNull;
  }

  static List<AiConnection> listFromJson(Object? json) {
    if (json is! List) return defaults;
    final services = <String, AiConnection>{};
    for (final item in json.whereType<Map>()) {
      final id = item["id"];
      if (id is! String || id.trim().isEmpty) continue;
      final key = id.trim().toLowerCase();
      services[key] ??= AiConnection(
        id: key,
        name: (item["name"] as String? ?? "").trim(),
        type: AiService.find("${item["type"]}") ?? AiService.custom,
      );
    }
    return services.values.toList();
  }

  static bool isDefaultList(List<AiConnection> services) =>
      services.length == defaults.length &&
      services.indexed.every((s) => s.$2 == defaults[s.$1]);

  Map<String, dynamic> toJson() => {
    "id": id,
    if (name.isNotEmpty) "name": name,
    "type": type.name,
  };

  @override
  bool operator ==(Object other) =>
      other is AiConnection &&
      other.id == id &&
      other.name == name &&
      other.type == type;

  @override
  int get hashCode => Object.hash(id, name, type);
}
