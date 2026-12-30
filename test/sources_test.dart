import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/mdx/mdx_book.dart";
import "package:dictbund/mdx/mdx_cache.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;

class _Profiles implements AiProfiles {
  final String endpoint;
  _Profiles(this.endpoint);
  @override
  Future<AiProfile?> read(String id) async =>
      AiProfile(endpoint, "local-test-key");
  @override
  Future<void> save(String id, AiProfile? profile) =>
      throw UnimplementedError();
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
          '<link rel="stylesheet" href="book.css">'
          '<script src="enhance.js"></script>'
          '<script src="https://evil.example/track.js"></script>'
          '<iframe src="https://evil.example"></iframe>'
          '<b onclick="toggle()">房屋</b><img src="a.png">'
          '<a href="sound://a.mp3">Play</a><script>inlineRun()</script>',
        ),
        "loop": utf8.encode("@@@LINK=loop"),
      });
      final mdd = await fixture(dir, "Book.mdd", {
        r"\a.mp3": [1, 2, 3],
        r"\a.png": [3, 2, 1],
        r"\book.css": utf8.encode(
          "b{color:red} @font-face{src:url('ipa.woff2')}",
        ),
        r"\ipa.woff2": [9, 8, 7],
        r"\enhance.js": utf8.encode("function toggle(){return 1;}"),
      });
      const entry = DictionaryEntry(id: "d", name: "本地", mdx: "Book.mdx");
      final saved = Library.decode(Library.empty.addDictionary(entry).encode())
          .dictionary("d")!;
      expect(saved.kind, DictionaryKind.local);
      final files = MdxImporter.locate([saved.mdx!], [dir.path]).values.single;
      expect(p.equals(files.path, path), isTrue);
      expect(p.equals(files.resources.single, mdd), isTrue);
      final book = MdxBook(
        files,
        cache: MdxIndexCache.inDirectory(Directory("${dir.path}/cache")),
      );
      addTearDown(book.close);
      final result = await book.lookup("Gebäude");
      expect(result, contains('onclick="toggle()"'));
      expect(result, contains("房屋</b>"));
      expect(result, contains("data:image/png;base64,AwIB"));
      expect(result, contains("data:audio/mpeg;base64,AQID"));
      expect(result, contains("data:font/woff2;base64,CQgH"));
      expect(result, contains("b{color:red}"));
      expect(result, contains("function toggle(){return 1;}"));
      expect(result, contains("inlineRun()"));
      expect(result, contains("connect-src 'none'"));
      expect(result, isNot(contains("evil.example")));
      expect(result, isNot(contains("<iframe")));
      expect(await book.lookup("Haus"), result);
      expect(await book.lookup("loop"), isNull);
      expect(await book.lookup("missing"), isNull);
    },
  );

  test("a name with a bare percent sign does not break the article", () async {
    final asked = <String>[];
    Future<Uint8List?> read(String path) async {
      asked.add(path);
      return Uint8List.fromList([1]);
    }

    final result = await renderArticle('<img src="100%.png"><b>ok</b>', read);
    expect(asked, ["100%.png"]);
    expect(result, contains("<b>ok</b>"));
    expect(decodeLink("H%C3%A4user"), "Häuser");
  });

  test("an error in the middle of a stream is reported", () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      await req.drain<void>();
      req.response.headers.contentType = ContentType("text", "event-stream");
      req.response.write('data: {"choices":[{"delta":{"content":"Ha"}}]}\n\n');
      req.response.write(
        'data: {"error":{"code":502,"message":"Provider disconnected"}}\n\n',
      );
      await req.response.close();
    });
    final request = AiRequest(
      _Profiles("http://127.0.0.1:${server.port}/v1/chat/completions"),
    );
    final target = await request.resolve(
      const WebDictionaryApi(provider: "deepseek", model: "m"),
    );
    final chunks = <String>[];
    Object? error;
    try {
      await request
          .streamChatResolved(target, const [AiMessage.user("Haus")])
          .forEach(chunks.add);
    } catch (err) {
      error = err;
    }
    expect(chunks, ["Ha"]);
    expect(error, isA<ApiStatus>().having((e) => e.code, "code", 502));
    expect("$error", contains("Provider disconnected"));
  });

  test("MdxIndexCache builds .cidx outside user folder, reloads from cache, and clears cleanly", () async {
    final userDir = await Directory.systemTemp.createTemp("dictbund-mdx-");
    final cacheDir = await Directory.systemTemp.createTemp("dictbund-cidx-");
    addTearDown(() {
      userDir.deleteSync(recursive: true);
      cacheDir.deleteSync(recursive: true);
    });
    final sub = await Directory("${userDir.path}/de").create();
    await fixture(sub, "Langenscheidt.mdx", {
      "Haus": utf8.encode('<link rel="stylesheet" href="side.css"><b>房子</b>'),
    });
    await fixture(sub, "Langenscheidt.mdd", {
      r"\a.png": [1, 2, 3],
    });
    await fixture(sub, "Langenscheidt.1.mdd", {
      r"\b.png": [4, 5, 6],
    });
    await File("${sub.path}/side.css").writeAsString("b{font-weight:700}");

    // Recursive folder scan finds subfolder MDX and auto-pairs multi-volume MDDs.
    final discovered = await MdxImporter.scanFolders([userDir.path]);
    expect(discovered.length, 1);
    expect(discovered.single.path, "de/Langenscheidt.mdx");
    const path = "de/Langenscheidt.mdx";
    MdxFiles? locate(String folder) =>
        MdxImporter.locate([path], [folder])[path];
    final files = locate(userDir.path)!;
    expect(files.resources.length, 2);

    // First sync adds dictionary; renaming and adding to preset survives refresh.
    final first = MdxImporter.addDiscovered(Library.empty, discovered);
    final renamed = first.dictionaries.single.copyWith(
      name: "朗氏德语",
      label: "德中",
    );
    final withCustom = first.updateDictionary(renamed);
    final again = MdxImporter.addDiscovered(withCustom, discovered);
    expect(again, same(withCustom));

    // Opening with MdxIndexCache writes .cidx to cacheDir (never userDir) and loads sidecar CSS.
    final cache = MdxIndexCache.inDirectory(cacheDir);
    final book1 = MdxBook(files, cache: cache);
    final html = await book1.lookup("Haus");
    await book1.close();
    expect(html, contains("b{font-weight:700}"));
    expect(
      userDir.listSync(recursive: true).where((e) => e.path.endsWith(".cidx")),
      isEmpty,
    );
    final stats = await cache.stats();
    expect(stats.count, greaterThanOrEqualTo(1));
    expect(stats.bytes, greaterThan(0));

    // Second open reads directly from .cidx cache cleanly.
    final book2 = MdxBook(files, cache: cache);
    expect(await book2.lookup("Haus"), html);
    await book2.close();

    // Removing a folder drops only the indexes no longer used.
    final used = (await cache.stats()).count;
    await File("${cacheDir.path}/old.cidx").writeAsBytes([1]);
    await cache.keepOnly(files.paths);
    expect((await cache.stats()).count, used);

    // Clearing cache removes all .cidx files.
    await cache.clear();
    expect((await cache.stats()).count, 0);

    // On another device the copied folder has another name and place. The
    // synced entry finds its file there and is not added again.
    final synced = Library.decode(withCustom.encode());
    final other = await userDir.rename("${userDir.path}-phone");
    expect(locate(userDir.path), isNull);
    expect(
      MdxImporter.addDiscovered(
        synced,
        await MdxImporter.scanFolders([other.path]),
      ),
      same(synced),
    );
    expect(locate(other.path)!.resources.length, 2);

    // The same path in a second folder is the same dictionary, and a folder
    // added on top of another one does not list its files twice.
    final nested = [other.path, "${other.path}/de"];
    expect(await MdxImporter.scanFolders(nested), hasLength(1));

    // A deleted file leaves the entry alone.
    await File("${other.path}/de/Langenscheidt.mdx").delete();
    expect(locate(other.path), isNull);
    expect(
      MdxImporter.addDiscovered(
        synced,
        await MdxImporter.scanFolders([other.path]),
      ),
      same(synced),
    );
    expect(MdxImporter.locate(["../x.mdx"], [other.path]), isEmpty);
    await other.rename(userDir.path);
  });

  test(
    "API fetches models, streams SSE deltas, and selects sentence prompt",
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = "http://127.0.0.1:${server.port}/v1/chat/completions";
      final profiles = _Profiles(url);
      final received = <String>[];
      server.listen((req) async {
        expect(req.headers.value("Authorization"), "Bearer local-test-key");
        if (req.uri.path == "/v1/models") {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            '{"data":[{"id":"deepseek-reasoner"},{"id":"deepseek-chat"}]}',
          );
          await req.response.close();
          return;
        }
        final body = jsonDecode(await utf8.decoder.bind(req).join());
        received.add(body["messages"][0]["content"] as String);
        expect(body["model"], "deepseek-chat");
        if (body["stream"] == true) {
          req.response.headers.contentType = ContentType(
            "text",
            "event-stream",
            charset: "utf-8",
          );
          req.response.write(
            'data: {"choices":[{"delta":{"content":"早"}}]}\n\n',
          );
          req.response.write(
            'data: {"choices":[{"delta":{"content":"上好"}}]}\n\n',
          );
          req.response.write("data: [DONE]\n\n");
        } else {
          req.response.headers.contentType = ContentType.json;
          req.response.write('{"choices":[{"message":{"content":"房子"}}]}');
        }
        await req.response.close();
      });

      expect(
        AiProfile.modelsUri("https://openrouter.ai/api/v1/chat/completions")
            .toString(),
        "https://openrouter.ai/api/v1/models",
      );
      expect(
        AiProfile.modelsUri("https://api.deepseek.com/chat/completions")
            .toString(),
        "https://api.deepseek.com/models",
      );

      final models = await AiRequest(profiles)
          .fetchModels(AiService.deepseek, AiProfile(url, "local-test-key"));
      expect(models, ["deepseek-chat", "deepseek-reasoner"]);

      const api = WebDictionaryApi(
        provider: "deepseek",
        model: "deepseek-chat",
      );
      Future<String> ask(WebDictionaryApi api, String question) async {
        final request = AiRequest(profiles);
        return request.lookupResolved(await request.resolve(api), question);
      }

      expect(await ask(api, "Define Haus"), "房子");

      final req = AiRequest(profiles);
      final target = await req.resolve(api);
      final chunks = await req.streamChatResolved(target, [
        const AiMessage.user("Define Guten Morgen"),
      ]).toList();
      expect(chunks, ["早", "上好"]);

      expect(received, ["Define Haus", "Define Guten Morgen"]);
      expect(jsonEncode(api.toJson()), isNot(contains("local-test-key")));
      expect(AiProfile.validEndpoint("http://example.org"), isFalse);
      await expectLater(
        ask(api.copyWith(model: ""), "x"),
        throwsA(AiFailure.setup),
      );
      await expectLater(
        ask(api.copyWith(provider: "no-such-service"), "x"),
        throwsA(AiFailure.setup),
      );
    },
  );
}
