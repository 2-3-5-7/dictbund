import "dart:convert";
import "dart:io";

import "package:dictbund/api/github_sync.dart";
import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/backup.dart";
import "package:dictbund/data/history.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter/foundation.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

Library _sampleLibrary(String dictName) => Library.empty.addDictionary(
  DictionaryEntry(
    id: "d1",
    name: dictName,
    web: const WebDictionaryConfig(urlTemplate: "https://example.com/<word>"),
  ),
);

/// Minimal in-memory GitHub REST API server supporting Contents + Git Data API.
class _FakeGitHubServer {
  late final HttpServer server;
  final commits = <Map<String, Object>>[]; // oldest -> newest
  final snapshots =
      <String, Map<String, String>>{}; // commitSha -> path -> content
  final trees = <String, Map<String, String>>{}; // treeSha -> path -> content
  int _seq = 0;

  Future<String> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(_handle);
    return "http://127.0.0.1:${server.port}";
  }

  Future<void> close() => server.close(force: true);

  String _nextSha(String prefix) =>
      "$prefix${(++_seq).toString().padLeft(6, "0")}abcdef";

  /// Like Git, the same files always make the same tree.
  String _treeSha(Map<String, String> files) {
    for (final MapEntry(:key, :value) in trees.entries) {
      if (mapEquals(value, files)) return key;
    }
    final sha = _nextSha("t");
    trees[sha] = files;
    return sha;
  }

  Future<void> _handle(HttpRequest req) async {
    final auth = req.headers.value(HttpHeaders.authorizationHeader);
    if (auth != "Bearer valid-token") {
      req.response.statusCode = 401;
      req.response.write('{"message":"Bad credentials"}');
      await req.response.close();
      return;
    }

    final path = req.uri.path;
    final method = req.method;
    final bodyText = await utf8.decoder.bind(req).join();
    final Map<String, dynamic> body = bodyText.isEmpty
        ? const {}
        : (jsonDecode(bodyText) as Map).cast<String, dynamic>();

    void sendJson(int status, Object data) {
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(data));
    }

    // GET /repos/u/r/git/ref/heads/main
    if (method == "GET" && path == "/repos/u/r/git/ref/heads/main") {
      if (commits.isEmpty) {
        sendJson(409, {"message": "Git Repository is empty."});
      } else {
        sendJson(200, {
          "object": {"sha": commits.last["sha"]},
        });
      }
      await req.response.close();
      return;
    }

    // PUT /repos/u/r/contents/:file (bootstrap)
    if (method == "PUT" && path.startsWith("/repos/u/r/contents/")) {
      final file = path.substring("/repos/u/r/contents/".length);
      final content = utf8.decode(base64Decode(body["content"] as String));
      final prevFiles = commits.isEmpty
          ? <String, String>{}
          : Map<String, String>.from(snapshots[commits.last["sha"]]!);
      prevFiles[file] = content;
      final treeSha = _treeSha(prevFiles);
      final commitSha = _nextSha("c");
      snapshots[commitSha] = prevFiles;
      commits.add({
        "sha": commitSha,
        "tree": treeSha,
        "message": body["message"] as String,
        "date": DateTime.utc(2026, 12, 26, 10, _seq).toIso8601String(),
      });
      sendJson(201, {
        "commit": {"sha": commitSha},
      });
      await req.response.close();
      return;
    }

    // GET /repos/u/r/git/commits/:sha
    if (method == "GET" && path.startsWith("/repos/u/r/git/commits/")) {
      final sha = path.substring("/repos/u/r/git/commits/".length);
      final c = commits.where((e) => e["sha"] == sha).firstOrNull;
      if (c == null) {
        sendJson(404, {"message": "Not Found"});
      } else {
        sendJson(200, {
          "sha": sha,
          "tree": {"sha": c["tree"]},
        });
      }
      await req.response.close();
      return;
    }

    // POST /repos/u/r/git/trees
    if (method == "POST" && path == "/repos/u/r/git/trees") {
      final baseTree = body["base_tree"] as String;
      final nextFiles = Map<String, String>.from(trees[baseTree] ?? const {});
      for (final item in body["tree"] as List) {
        final m = (item as Map).cast<String, dynamic>();
        nextFiles[m["path"] as String] = m["content"] as String;
      }
      sendJson(201, {"sha": _treeSha(nextFiles)});
      await req.response.close();
      return;
    }

    // POST /repos/u/r/git/commits
    if (method == "POST" && path == "/repos/u/r/git/commits") {
      final treeSha = body["tree"] as String;
      final commitSha = _nextSha("c");
      snapshots[commitSha] = Map<String, String>.from(trees[treeSha]!);
      commits.add({
        "sha": commitSha,
        "tree": treeSha,
        "message": body["message"] as String,
        "date": DateTime.utc(2026, 12, 26, 10, _seq).toIso8601String(),
      });
      sendJson(201, {"sha": commitSha});
      await req.response.close();
      return;
    }

    // PATCH /repos/u/r/git/refs/heads/main
    if (method == "PATCH" && path == "/repos/u/r/git/refs/heads/main") {
      sendJson(200, {
        "object": {"sha": body["sha"]},
      });
      await req.response.close();
      return;
    }

    // GET /repos/u/r/commits
    if (method == "GET" && path == "/repos/u/r/commits") {
      final list = commits.reversed.map((c) {
        return {
          "sha": c["sha"],
          "commit": {
            "message": c["message"],
            "committer": {"date": c["date"]},
          },
        };
      }).toList();
      sendJson(200, list);
      await req.response.close();
      return;
    }

    // GET /repos/u/r/contents/:file?ref=...
    if (method == "GET" && path.startsWith("/repos/u/r/contents/")) {
      final file = path.substring("/repos/u/r/contents/".length);
      final ref = req.uri.queryParameters["ref"] ?? "main";
      final sha = ref == "main"
          ? (commits.isEmpty ? "" : commits.last["sha"] as String)
          : ref;
      final content = snapshots[sha]?[file];
      if (content == null) {
        sendJson(404, {"message": "Not Found"});
      } else {
        final accept = req.headers.value(HttpHeaders.acceptHeader) ?? "";
        if (accept.contains("raw")) {
          req.response.statusCode = 200;
          req.response.write(content);
        } else {
          sendJson(200, {
            "sha": "blob-$sha-$file",
            "content": base64Encode(utf8.encode(content)),
          });
        }
      }
      await req.response.close();
      return;
    }

    sendJson(404, {"message": "Unhandled $method $path"});
    await req.response.close();
  }
}

void main() {
  group("BackupBundle", () {
    test(
      "round-trips library-only, full backup, and standalone library.json",
      () {
        final lib = _sampleLibrary("Duden");
        final hist = LookupHistory.empty.record(
          original: "Häusern",
          canonical: "Haus",
          language: "de",
          kind: PresetTextKind.word,
        );
        final cache = ApiCache.empty.put(
          query: "Haus",
          dictionaryName: "AI",
          service: "deepseek",
          model: "deepseek-chat",
          prompt: "Define Haus",
          response: "房子",
        );

        final libOnly = BackupBundle(
          library: lib,
          exportedAt: DateTime.utc(2026, 12, 26),
        );
        final backOnly = BackupBundle.decode(libOnly.encode());
        expect(backOnly.library.dictionaries.single.name, "Duden");
        expect(backOnly.history, isNull);
        expect(backOnly.apiCache, isNull);

        final full = BackupBundle(
          library: lib,
          history: hist,
          apiCache: cache,
          exportedAt: DateTime.utc(2026, 12, 26),
        );
        final backFull = BackupBundle.decode(full.encode());
        expect(backFull.library.dictionaries.single.name, "Duden");
        expect(backFull.history!.entries.single.word, "Haus");
        expect(backFull.apiCache!.length, 1);

        // Standalone library.json also imports cleanly.
        final fromLibraryJson = BackupBundle.decode(lib.encode());
        expect(fromLibraryJson.library.dictionaries.single.name, "Duden");
        expect(fromLibraryJson.history, isNull);

        expect(
          () => BackupBundle.decode('{"format":"unknown"}'),
          throwsFormatException,
        );
        // The right format with a wrong type inside.
        expect(
          () => BackupBundle.decode(
            '{"format":"dictbund-library","dictionaries":"none"}',
          ),
          throwsFormatException,
        );
      },
    );
  });

  group("GitHubSyncClient", () {
    setUp(() => HttpOverrides.global = null);

    test("pushes atomic commits, pulls historical versions, and re-pushes restored version", () async {
      final fake = _FakeGitHubServer();
      final base = await fake.start();
      addTearDown(fake.close);

      const config = GitHubSyncConfig(
        repo: "u/r",
        branch: "main",
        token: "valid-token",
      );
      final client = GitHubSyncClient(config, apiBase: base);

      // 1. First push onto an empty repo (library only).
      final push1 = await client.push(library: _sampleLibrary("V1 Dict"));
      final sha1 = push1.sha;
      expect(push1.unchanged, isFalse);
      expect(fake.commits.length, 1);

      // Pushing identical library skips creating a duplicate commit.
      final pushDup = await client.push(library: _sampleLibrary("V1 Dict"));
      expect(pushDup.unchanged, isTrue);
      expect(fake.commits.length, 1);

      // 2. Second push with library + history + apiCache -> 1 atomic commit.
      final hist = LookupHistory.empty.record(
        original: "Haus",
        canonical: "Haus",
        language: "de",
        kind: PresetTextKind.word,
      );
      final cache = ApiCache.empty.put(
        query: "Haus",
        dictionaryName: "AI",
        service: "deepseek",
        model: "deepseek-chat",
        prompt: "Define Haus",
        response: "房子",
      );
      final sha2 = (await client.push(
        library: _sampleLibrary("V2 Dict"),
        history: hist,
        apiCache: cache,
      )).sha;
      expect(fake.commits.length, 2);

      // The same files again make no commit either.
      final again = await client.push(
        library: _sampleLibrary("V2 Dict"),
        history: hist,
        apiCache: cache,
      );
      expect(again.unchanged, isTrue);
      expect(again.sha, sha2);
      expect(fake.commits.length, 2);

      // 3. Third push (suppose user messed up CSS in V3).
      final sha3 = (await client.push(library: _sampleLibrary("V3 Broken")))
          .sha;
      expect(fake.commits.length, 3);

      // Recent commits list returns latest first: V3, V2, V1.
      final recent = await client.listCommits(limit: 5);
      expect(recent.map((c) => c.sha).toList(), [sha3, sha2, sha1]);

      // Pull earlier version (sha2) with history & cache.
      final restored = await client.pull(
        ref: sha2,
        includeHistoryAndCache: true,
      );
      expect(restored.library.dictionaries.single.name, "V2 Dict");
      expect(restored.history!.entries.single.word, "Haus");
      expect(restored.apiCache!.length, 1);

      // Re-pushing restored version creates a new commit #4 on top of main!
      final sha4 = (await client.push(library: restored.library)).sha;
      expect(fake.commits.length, 4);
      expect(sha4, isNot(sha3));

      // Pulling latest now returns V2 Dict cleanly.
      final latest = await client.pull();
      expect(latest.library.dictionaries.single.name, "V2 Dict");
      expect(latest.history, isNull);
    });

    test("reports invalid config and auth errors cleanly", () async {
      final fake = _FakeGitHubServer();
      final base = await fake.start();
      addTearDown(fake.close);

      await expectLater(
        GitHubSyncClient(const GitHubSyncConfig(), apiBase: base).listCommits(),
        throwsA(
          isA<GitHubSyncException>().having(
            (e) => e.kind,
            "kind",
            GitHubSyncErrorKind.invalidConfig,
          ),
        ),
      );

      await expectLater(
        GitHubSyncClient(
          const GitHubSyncConfig(repo: "u/r", token: "wrong"),
          apiBase: base,
        ).listCommits(),
        throwsA(
          isA<GitHubSyncException>().having(
            (e) => e.kind,
            "kind",
            GitHubSyncErrorKind.auth,
          ),
        ),
      );
    });

    test("default commit message includes device tag", () async {
      expect(
        buildSyncDeviceTag(operatingSystem: "windows", hostOrModel: "Zack-PC"),
        "[PC · Zack-PC]",
      );
      expect(
        buildSyncDeviceTag(
          operatingSystem: "android",
          hostOrModel: "Redmi K60",
        ),
        "[Android · Redmi K60]",
      );
      expect(
        buildSyncDeviceTag(
          operatingSystem: "windows",
          hostOrModel: "localhost",
        ),
        "[PC]",
      );
      final fake = _FakeGitHubServer();
      final base = await fake.start();
      addTearDown(fake.close);
      final client = GitHubSyncClient(
        const GitHubSyncConfig(
          repo: "u/r",
          branch: "main",
          token: "valid-token",
        ),
        apiBase: base,
      );
      await client.push(
        library: _sampleLibrary("Duden"),
        deviceTag: "[Android · Redmi K60]",
      );
      expect(
        fake.commits.last["message"],
        "[Android · Redmi K60] DictBund sync (1 dicts, 0 presets)",
      );
    });
  });

  testWidgets("SyncPage saves GitHub configuration to secure config store", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final configStore = MemoryGitHubSyncConfigStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          githubSyncConfigStoreProvider.overrideWithValue(configStore),
        ],
        child: MaterialApp(
          locale: const Locale("zh", "CN"),
          supportedLocales: const [Locale("zh", "CN"), Locale("en")],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildTheme(Palette.light),
          home: const SyncPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("2-3-5-7/dictbund-sync"), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey("githubRepoField")),
      "someone/other-repo",
    );
    await tester.enterText(
      find.byKey(const ValueKey("githubTokenField")),
      "github_pat_demo",
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(configStore.config.repo, "someone/other-repo");
    expect(configStore.config.branch, "main");
    expect(configStore.config.token, "github_pat_demo");
  });
}
