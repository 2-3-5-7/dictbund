// What changed between two libraries, in words short enough for the sync
// page and for the message of a pushed commit.

import "package:dictbund/data/ai_connection.dart";
import "package:dictbund/data/library.dart";

/// Reading a library back tidies a few fields, so both sides are compared
/// the way they would come out of a file.
Library _tidy(Library library) => Library.decode(library.encode());

bool sameLibrary(Library a, Library b) =>
    identical(a, b) || _tidy(a).encode() == _tidy(b).encode();

/// The changes that turn [from] into [to], one line each. Empty exactly when
/// [sameLibrary] holds.
List<String> describeLibraryChanges(
  Library from,
  Library to, {
  required bool chinese,
}) {
  if (sameLibrary(from, to)) return const [];
  final lines = _LibraryDiff(_tidy(from), _tidy(to), chinese).describe();
  return lines.isEmpty ? [chinese ? "修改了其他设置" : "Change settings"] : lines;
}

/// A commit message: as many changes as fit in the subject, and the whole
/// list below when they do not all fit.
String syncCommitMessage({
  required String tag,
  required List<String> changes,
  required bool chinese,
}) {
  const roomy = 50;
  const longest = 80;
  final separator = chinese ? "；" : "; ";
  var subject = changes.first;
  var used = 1;
  while (used < changes.length &&
      subject.length + separator.length + changes[used].length <= roomy) {
    subject += "$separator${changes[used++]}";
  }
  var complete = used == changes.length;
  if (subject.length > longest) {
    subject = "${String.fromCharCodes(subject.runes.take(longest - 1))}…";
    complete = false;
  }
  if (used < changes.length) {
    subject += chinese
        ? " 等 ${changes.length} 处改动"
        : " (+${changes.length - used} more)";
  }
  final head = "$tag $subject";
  return complete ? head : "$head\n\n${changes.map((c) => "- $c").join("\n")}";
}

class _LibraryDiff {
  final Library from;
  final Library to;
  final bool chinese;

  _LibraryDiff(this.from, this.to, this.chinese);

  String _t(String zh, String en) => chinese ? zh : en;

  String _clean(String text) => text.replaceAll(RegExp(r"\s+"), " ").trim();

  /// The label is added only where two dictionaries share the name.
  String _name(DictionaryEntry entry) {
    final sharing = {
      for (final d in [...from.dictionaries, ...to.dictionaries])
        if (d.name == entry.name) d.id,
    };
    return _clean(sharing.length > 1 ? entry.fullName : entry.name);
  }

  String _names(Iterable<DictionaryEntry> entries) {
    final names = entries.map(_name).toList();
    final shown = names.take(4).join(_t("、", ", "));
    return names.length <= 4
        ? shown
        : _t("$shown 等 ${names.length} 本", "$shown (${names.length} in all)");
  }

  List<String> describe() => [
    ..._dictionaries(),
    ..._presets(),
    ..._services(),
    ..._prompts(),
  ];

  String _service(AiConnection service) => service.name.isNotEmpty
      ? _clean(service.name)
      : service.type == AiService.custom
      ? _t("OpenAI 兼容接口", service.type.label)
      : service.type.label;

  Iterable<String> _services() sync* {
    for (final after in to.services) {
      final before = from.service(after.id);
      final name = _service(after);
      if (before == null) {
        yield _t("新增 AI 服务“$name”", "Add AI service “$name”");
        continue;
      }
      final old = _service(before);
      if (before.type != after.type) {
        yield _t("修改 AI 服务“$name”的类型", "Change the type of AI service “$name”");
      } else if (old != name) {
        yield _t(
          "AI 服务“$old”改名为“$name”",
          "Rename AI service “$old” to “$name”",
        );
      }
    }
    for (final before in from.services) {
      if (to.service(before.id) != null) continue;
      final name = _service(before);
      yield _t("删除 AI 服务“$name”", "Remove AI service “$name”");
    }
  }

  Iterable<String> _prompts() sync* {
    for (final after in to.prompts) {
      final before = from.prompt(after.id);
      final name = _clean(after.name);
      if (before == null) {
        yield _t("新增提示词模板“$name”", "Add prompt template “$name”");
        continue;
      }
      if (before.name != after.name) {
        final old = _clean(before.name);
        yield _t(
          "提示词模板“$old”改名为“$name”",
          "Rename prompt template “$old” to “$name”",
        );
      }
      if (before.text != after.text) {
        yield _t("修改提示词模板“$name”", "Change prompt template “$name”");
      }
    }
    for (final before in from.prompts) {
      if (to.prompt(before.id) != null) continue;
      final name = _clean(before.name);
      yield _t("删除提示词模板“$name”", "Remove prompt template “$name”");
    }
  }

  Iterable<String> _dictionaries() sync* {
    final added = to.dictionaries.where((d) => from.dictionary(d.id) == null);
    final removed = from.dictionaries.where((d) => to.dictionary(d.id) == null);
    if (added.isNotEmpty) yield _t("新增 ", "Add ") + _names(added);
    if (removed.isNotEmpty) yield _t("删除 ", "Remove ") + _names(removed);

    for (final after in to.dictionaries) {
      final before = from.dictionary(after.id);
      if (before == null) continue;
      final name = _name(after);
      if (before.name != after.name) {
        final old = _clean(before.name);
        yield _t("“$old”改名为“$name”", "Rename “$old” to “$name”");
      }
      if (before.enabled != after.enabled) {
        yield after.enabled
            ? _t("启用 $name", "Turn on $name")
            : _t("停用 $name", "Turn off $name");
      }
      final fields = _changedFields(before, after);
      if (fields.isNotEmpty) {
        final list = fields.join(_t("、", ", "));
        final gap = list.startsWith("CSS") ? " " : "";
        yield _t("修改 $name 的$gap$list", "Change $list of $name");
      }
    }
    if (_reordered(
      [for (final d in from.dictionaries) d.id],
      [for (final d in to.dictionaries) d.id],
    )) {
      yield _t("调整词典顺序", "Reorder dictionaries");
    }
  }

  Iterable<String> _presets() sync* {
    for (final after in to.presets) {
      final before = from.preset(after.id);
      final name = _clean(after.name);
      if (before == null) {
        yield _t("新增预设“$name”", "Add preset “$name”");
        continue;
      }
      if (before.name != after.name) {
        final old = _clean(before.name);
        yield _t("预设“$old”改名为“$name”", "Rename preset “$old” to “$name”");
      }
      if (before.enabled != after.enabled) {
        yield after.enabled
            ? _t("启用预设“$name”", "Turn on preset “$name”")
            : _t("停用预设“$name”", "Turn off preset “$name”");
      }
      if (before.rule != after.rule) {
        yield _t("修改“$name”的适用条件", "Change when “$name” applies");
      }
      final added = [
        for (final id in after.dictionaryIds)
          if (!before.dictionaryIds.contains(id)) ?to.dictionary(id),
      ];
      // A deleted dictionary leaves its presets too; that is said already.
      final removed = [
        for (final id in before.dictionaryIds)
          if (!after.dictionaryIds.contains(id)) ?to.dictionary(id),
      ];
      if (added.isNotEmpty) {
        final list = _names(added);
        yield _t("“$name”增加 $list", "Add $list to “$name”");
      }
      if (removed.isNotEmpty) {
        final list = _names(removed);
        yield _t("“$name”去掉 $list", "Take $list out of “$name”");
      }
      if (_reordered(before.dictionaryIds, after.dictionaryIds)) {
        yield _t("调整“$name”里的顺序", "Reorder “$name”");
      }
    }
    for (final before in from.presets) {
      if (to.preset(before.id) != null) continue;
      final name = _clean(before.name);
      yield _t("删除预设“$name”", "Remove preset “$name”");
    }
    if (_reordered(
      [for (final p in from.presets) p.id],
      [for (final p in to.presets) p.id],
    )) {
      yield _t("调整预设顺序", "Reorder presets");
    }
  }

  /// Whether the ids found in both lists come in another order.
  bool _reordered(List<String> before, List<String> after) {
    final kept = before.where(after.contains).toList();
    final now = after.where(before.contains).toList();
    if (kept.length != now.length) return false;
    for (var i = 0; i < kept.length; i++) {
      if (kept[i] != now[i]) return true;
    }
    return false;
  }

  Set<String> _changedFields(DictionaryEntry before, DictionaryEntry after) {
    final a = _fields(before);
    final b = _fields(after);
    return {
      for (final key in {...a.keys, ...b.keys})
        if (a[key] != b[key]) _fieldName(key),
    };
  }

  Map<String, String> _fields(DictionaryEntry entry) {
    final fields = <String, String>{"label": entry.label};
    for (final MapEntry(:key, :value)
        in (entry.web?.toJson() ?? const <String, dynamic>{}).entries) {
      if (value is Map) {
        for (final inner in value.entries) {
          fields["$key.${inner.key}"] = "${inner.value}";
        }
      } else {
        fields[key] = "$value";
      }
    }
    if (entry.mdx case final mdx?) fields["mdx"] = mdx;
    return fields;
  }

  String _fieldName(String key) => switch (key) {
    "label" => _t("标签", "label"),
    "url" => _t("网址", "address"),
    "css" => "CSS",
    "adBlock" => _t("去广告", "ad blocking"),
    "mdx" => _t("词典文件", "files"),
    "chat.prompt" || "api.prompt" => _t("提示词模板", "prompt template"),
    "api.provider" => _t("AI 服务", "AI service"),
    "api.model" => _t("模型", "model"),
    "api.reasoningEffort" => _t("推理强度", "reasoning effort"),
    "api.extraParams" => _t("附加请求", "extra parameters"),
    _ when key.startsWith("chat.") => _t("网页输入设置", "page input"),
    _ => _t("其他设置", "other settings"),
  };
}
