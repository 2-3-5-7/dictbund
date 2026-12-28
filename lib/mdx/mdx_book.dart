import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:dictbund/mdx/mdx_cache.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dict_reader/dict_reader.dart";
import "package:html/dom.dart";
import "package:html/parser.dart" as html;
import "package:path/path.dart" as p;

class MdxBook {
  final MdxFiles files;
  final MdxIndexCache cache;
  MdxBook(this.files, {MdxIndexCache? cache})
    : cache = cache ?? MdxIndexCache.shared;
  final _readers = <String, DictReader>{};
  Future<void> _tail = Future.value();
  bool _closed = false;

  Future<DictReader> _open(String path) async {
    if (_closed) throw StateError("Closed");
    final existing = _readers[path];
    if (existing != null) return existing;
    final reader = await cache.openReader(path);
    if (_closed) {
      await reader.close();
      throw StateError("Closed");
    }
    return _readers[path] = reader;
  }

  // Serialise reads: a reader shares its file cursor across records.
  Future<String?> lookup(String word) {
    final next = _tail.then((_) async {
      final reader = await _open(files.path);
      final entries = await _resolve(reader, word, {});
      if (entries.isEmpty) return null;
      return renderArticle(entries.join("<hr>"), _resource);
    });
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<List<String>> _resolve(
    DictReader reader,
    String query,
    Set<String> seen,
  ) async {
    if (seen.length >= 12 || !seen.add(query)) return [];
    final entries = await reader.lookup(query);
    final result = <String>[];
    for (final entry in entries) {
      final text = (await entry.readText()).replaceAll("\u0000", "").trim();
      if (text.startsWith("@@@LINK=")) {
        result.addAll(await _resolve(reader, text.substring(8).trim(), seen));
      } else if (text.isNotEmpty) {
        result.add(text);
      }
    }
    return result;
  }

  Future<Uint8List?> _resource(String path) async {
    for (final file in files.resources) {
      final data = await (await _open(file)).getResource(path);
      if (data != null) return data;
    }
    // Also allow companion CSS, JS, and font assets sitting directly beside
    // the MDX file (single basename only; never traverse parent directories).
    final ext = p.extension(path).toLowerCase();
    if (_sidecarExtensions.contains(ext)) {
      final normalized = path.replaceAll(r"\", "/");
      final safeName = p.posix.basename(normalized);
      if (safeName.isNotEmpty && safeName != "." && safeName != "..") {
        final sidecar = File(p.join(p.dirname(files.path), safeName));
        if (await sidecar.exists()) {
          return sidecar.readAsBytes();
        }
      }
    }
    return null;
  }

  Future<void> close() async {
    _closed = true;
    await _tail;
    for (final reader in _readers.values) {
      await reader.close();
    }
    _readers.clear();
  }
}

const _sidecarExtensions = {".css", ".js", ".woff", ".woff2", ".ttf", ".otf"};

const _types = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".gif": "image/gif",
  ".svg": "image/svg+xml",
  ".mp3": "audio/mpeg",
  ".ogg": "audio/ogg",
  ".wav": "audio/wav",
  ".m4a": "audio/mp4",
  ".aac": "audio/aac",
  ".opus": "audio/ogg",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
};

final _cssUrlPattern = RegExp(
  r'''url\(\s*(['"]?)([^)'"]+)\1\s*\)''',
  caseSensitive: false,
);

String? _decodeLocalAssetPath(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty ||
      trimmed.contains("://") ||
      trimmed.startsWith("//") ||
      trimmed.startsWith("data:") ||
      trimmed.startsWith("blob:") ||
      trimmed.startsWith("#")) {
    return null;
  }
  return decodeLink(trimmed.split("#").first.split("?").first);
}

/// Undoes percent encoding. Dictionaries also write bare names such as
/// `100%.png`, which are not valid encoding and are kept as they are.
String decodeLink(String raw) {
  try {
    return Uri.decodeComponent(raw);
  } catch (_) {
    return raw;
  }
}

Future<String> _inlineCssAssets(
  String css,
  Future<Uint8List?> Function(String) read,
) async {
  final matches = _cssUrlPattern.allMatches(css).toList();
  if (matches.isEmpty) return css;
  final out = StringBuffer();
  var cursor = 0;
  for (final m in matches) {
    out.write(css.substring(cursor, m.start));
    cursor = m.end;
    final raw = m.group(2) ?? "";
    final path = _decodeLocalAssetPath(raw);
    final mime = path == null ? null : _types[p.extension(path).toLowerCase()];
    final bytes = mime == null ? null : await read(path!);
    if (bytes != null) {
      out.write('url("data:$mime;base64,${base64Encode(bytes)}")');
    } else {
      out.write(m.group(0)!);
    }
  }
  out.write(css.substring(cursor));
  return out.toString();
}

/// Only serve embedded data, MDD assets, or same-folder sidecar CSS/JS/fonts.
/// Scripts execute inside an offline CSP sandbox (`connect-src 'none'`,
/// `allowFileAccess: false`) so rich MDX styling and collapsible controls work
/// without ever reaching the network or local filesystem.
Future<String> renderArticle(
  String source,
  Future<Uint8List?> Function(String) read,
) async {
  final doc = html.parse(source);
  for (final el in doc.querySelectorAll(
    "iframe,object,embed,base,meta,form,frame,video",
  )) {
    el.remove();
  }
  for (final el in doc.querySelectorAll("*")) {
    el.attributes.removeWhere((k, _) => k == "srcset" || k == "ping");
  }
  for (final el in doc.querySelectorAll("style")) {
    el.text = (await _inlineCssAssets(
      el.text,
      read,
    )).replaceAll(RegExp("</style", caseSensitive: false), "");
  }
  for (final el in doc.querySelectorAll("script")) {
    final rawSrc = el.attributes.remove("src");
    if (rawSrc != null) {
      final path = _decodeLocalAssetPath(rawSrc);
      if (path == null || p.extension(path).toLowerCase() != ".js") {
        el.remove();
        continue;
      }
      final bytes = await read(path);
      if (bytes == null) {
        el.remove();
        continue;
      }
      el.text = utf8
          .decode(bytes, allowMalformed: true)
          .replaceAll(RegExp("</script", caseSensitive: false), r"<\/script");
    } else if (el.text.isNotEmpty) {
      el.text = el.text.replaceAll(
        RegExp("</script", caseSensitive: false),
        r"<\/script",
      );
    }
  }
  for (final el in doc.querySelectorAll("img,link,a,audio,source")) {
    final link = el.localName == "a" || el.localName == "link";
    final raw = el.attributes.remove(link ? "href" : "src") ?? "";
    if (raw.isEmpty) continue;
    if (raw.startsWith("data:image/") && el.localName == "img") {
      el.attributes["src"] = raw;
      continue;
    }
    if (raw.startsWith("entry://") && el.localName == "a") {
      el.attributes["href"] = raw;
      continue;
    }
    final sound = raw.startsWith("sound://");
    if (el.localName == "a" && !sound) continue;
    final name = sound ? raw.substring(8) : raw;
    final path = _decodeLocalAssetPath(name);
    if (path == null) continue;
    final ext = p.extension(path).toLowerCase();
    if (el.localName == "link") {
      if (ext == ".css") {
        final css = await read(path);
        if (css != null) {
          final inlined = await _inlineCssAssets(
            utf8.decode(css, allowMalformed: true),
            read,
          );
          el.replaceWith(
            Element.tag("style")
              ..text = inlined.replaceAll(
                RegExp("</style", caseSensitive: false),
                "",
              ),
          );
        }
      }
      continue;
    }
    final mime = _types[ext];
    if (mime == null) continue;
    final bytes = await read(path);
    if (bytes == null) continue;
    final target = sound ? Element.tag("audio") : el;
    if (sound) el.replaceWith(target);
    if (target.localName == "audio") target.attributes["controls"] = "";
    target.attributes["src"] = "data:$mime;base64,${base64Encode(bytes)}";
  }
  return """<!doctype html><html><head>
<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data: blob:; media-src data: blob:; font-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>body{padding:8px;font:16px/1.6 sans-serif;overflow-wrap:anywhere}img,audio{max-width:100%}audio{vertical-align:middle;height:32px}</style>
${doc.head!.innerHtml}</head><body>${doc.body!.innerHtml}</body></html>""";
}
