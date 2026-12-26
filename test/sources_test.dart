import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/mdx/mdx_book.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:flutter_test/flutter_test.dart";

class _Profiles implements AiProfiles {
  final String endpoint;
  _Profiles(this.endpoint);
  @override
  Future<AiService> defaultService() async => AiService.custom;
  @override
  Future<AiProfile?> read(AiService service) async =>
      AiProfile(endpoint, "fallback", "local-test-key");
  @override
  Future<void> save(
    AiService service,
    AiProfile? profile, {
    bool makeDefault = false,
  }) => throw UnimplementedError();
}

// A small uncompressed MDict 1.0 file containing only test-owned data.
Future<String> fixture(
  Directory dir,
  String filename,
  Map<String, List<int>> records,
) async {
  final header = utf8.encode(
    '<Dictionary Encoding="UTF-8" GeneratedByEngineVersion="1.0" Encrypted="No"/>\u0000',
  );
  List<int> number(int n) =>
      (ByteData(4)..setUint32(0, n)).buffer.asUint8List();
  final keys = <int>[], body = <int>[];
  for (final MapEntry(:key, :value) in records.entries) {
    keys.addAll([...number(body.length), ...utf8.encode(key), 0]);
    body.addAll(value);
  }
  final file = File("${dir.path}/$filename");
  final count = number(records.length);
  await file.writeAsBytes([
    ...number(header.length),
    ...header,
    ...number(0),
    ...number(1),
    ...count,
    ...number(14),
    ...number(keys.length + 8),
    ...count,
    0,
    0,
    ...number(keys.length + 8),
    ...number(keys.length),
    ...List.filled(8, 0),
    ...keys,
    ...number(1),
    ...count,
    ...number(8),
    ...number(body.length + 8),
    ...number(body.length + 8),
    ...number(body.length),
    ...List.filled(8, 0),
    ...body,
  ]);
  return file.path;
}

void main() {
  test(
    "MDX and MDD records, links, media, repeated queries and missing words",
    () async {
      final dir = await Directory.systemTemp.createTemp("dictbund-book-");
      addTearDown(() => dir.delete(recursive: true));
      final path = await fixture(dir, "Book.mdx", {
        "Gebäude": utf8.encode("@@@LINK=Haus"),
        "Haus": utf8.encode(
          '<link rel="stylesheet" href="book.css"><b>房屋</b><img src="a.png"><a href="sound://a.mp3">Play</a><script>test()</script>',
        ),
        "loop": utf8.encode("@@@LINK=loop"),
      });
      final mdd = await fixture(dir, "Book.mdd", {
        r"\a.mp3": [1, 2, 3],
        r"\a.png": [3, 2, 1],
        r"\book.css": utf8.encode("b{color:red}"),
      });
      final files = await MdxImporter.prepare(MdxFiles(path, [mdd]), null);
      final entry = DictionaryEntry(id: "d", name: "本地", mdx: files);
      final saved = Library.decode(Library.empty.addDictionary(entry).encode())
          .dictionary("d")!;
      expect(saved.kind, DictionaryKind.local);
      expect(saved.mdx!.resources, [mdd]);
      final book = MdxBook(saved.mdx!);
      addTearDown(book.close);
      final result = await book.lookup("Gebäude");
      expect(result, contains("<b>房屋</b>"));
      expect(result, contains("data:image/png;base64,AwIB"));
      expect(result, contains("data:audio/mpeg;base64,AQID"));
      expect(result, contains("b{color:red}"));
      expect(result, isNot(contains("<script")));
      expect(await book.lookup("Haus"), result);
      expect(await book.lookup("loop"), isNull);
      expect(await book.lookup("missing"), isNull);
    },
  );

  test(
    "API uses local credentials, overrides model and selects sentence prompt",
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = "http://127.0.0.1:${server.port}";
      final profiles = _Profiles(url);
      final received = <String>[];
      server.listen((req) async {
        final body = jsonDecode(await utf8.decoder.bind(req).join());
        received.add(body["messages"][0]["content"] as String);
        if (body["model"] == "fallback") {
          expect(req.headers.value("x-api-key"), "local-test-key");
          req.response.write('{"content":[{"type":"text","text":"Claude"}]}');
        } else {
          expect(req.headers.value("Authorization"), "Bearer local-test-key");
          expect(body["model"], "override");
          req.response.write('{"choices":[{"message":{"content":"早上好"}}]}');
        }
        await req.response.close();
      });
      const api = WebDictionaryApi(
        model: "override",
        prompt: "Define <word>",
        translationPrompt: "Translate <word>",
      );
      expect(await AiRequest(profiles).lookup(api, "Guten Morgen"), "早上好");
      expect(
        await AiRequest(profiles)
            .lookup(api.copyWith(provider: "anthropic", model: ""), "Haus"),
        "Claude",
      );
      expect(received, ["Translate Guten Morgen", "Define Haus"]);
      expect(jsonEncode(api.toJson()), isNot(contains("local-test-key")));
      expect(AiProfile.validEndpoint("http://example.org"), isFalse);
      await expectLater(
        AiRequest(profiles)
            .lookup(api.copyWith(provider: "no-such-service"), "x"),
        throwsA(AiFailure.setup),
      );
    },
  );
}
