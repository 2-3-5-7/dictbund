import "dart:io";

import "package:dictbund/api/github_sync.dart";
import "package:dictbund/data/ai_connection.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_diff.dart";
import "package:dictbund/data/sync_record.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/state/sync_state.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

DictionaryEntry _dict(
  String id,
  String name, {
  String css = "",
  String label = "",
}) => DictionaryEntry(
  id: id,
  name: name,
  label: label,
  web: WebDictionaryConfig(
    urlTemplate: "https://$id.example.com/<word>",
    css: css,
  ),
);

final _base = Library(
  dictionaries: [_dict("a", "Duden"), _dict("b", "Gemini"), _dict("c", "Grok")],
  presets: const [
    Preset(id: "p", name: "德语查句", dictionaryIds: ["a", "b"]),
  ],
);

/// GitHub as a list of versions, oldest first.
class _FakeClient extends GitHubSyncClient {
  final List<(GitHubCommit, Library)> versions;

  _FakeClient(super.config, this.versions);

  @override
  Future<List<GitHubCommit>> listCommits({int limit = 5}) async {
    return [for (final (commit, _) in versions.reversed.take(limit)) commit];
  }

  @override
  Future<GitHubPullResult> pull({
    String? ref,
    bool includeHistoryAndCache = false,
  }) async {
    final (_, library) = versions.firstWhere((v) => v.$1.sha == ref);
    return GitHubPullResult(library: library);
  }

  @override
  Future<GitHubPushResult> push({
    required Library library,
    Object? history,
    Object? apiCache,
    String? message,
    String? deviceTag,
  }) async {
    final sha = "sha${versions.length + 1}000000";
    final date = DateTime.utc(2026);
    final commit = GitHubCommit(sha: sha, message: message!, date: date);
    versions.add((commit, library));
    return GitHubPushResult(sha: sha, unchanged: false, message: message);
  }
}

void main() {
  List<String> zh(Library from, Library to) =>
      describeLibraryChanges(from, to, chinese: true);

  group("describeLibraryChanges", () {
    test("says nothing for the same library", () {
      expect(zh(_base, Library.decode(_base.encode())), isEmpty);
    });

    test("names added, removed and edited dictionaries", () {
      final next = _base
          .removeDictionary("b")
          .removeDictionary("c")
          .addDictionary(_dict("d", "Luna"))
          .updateDictionary(_dict("a", "Duden", css: "p{}"));
      final withPreset = next.updatePreset(
        next.presets.single.copyWith(dictionaryIds: ["d", "a"]),
      );
      expect(zh(_base, withPreset), [
        "新增 Luna",
        "删除 Gemini、Grok",
        "修改 Duden 的 CSS",
        "“德语查句”增加 Luna",
      ]);
    });

    test("covers AI services", () {
      const relay = AiConnection(id: "r", name: "中转", type: AiService.custom);
      final added = _base.putService(relay);
      expect(zh(_base, added), ["新增 AI 服务“中转”"]);
      expect(zh(added, _base), ["删除 AI 服务“中转”"]);
      const renamed = AiConnection(
        id: "r",
        name: "Vertex",
        type: AiService.custom,
      );
      expect(zh(added, added.putService(renamed)), ["AI 服务“中转”改名为“Vertex”"]);
      const retyped = AiConnection(
        id: "r",
        name: "中转",
        type: AiService.deepseek,
      );
      expect(zh(added, added.putService(retyped)), ["修改 AI 服务“中转”的类型"]);
    });

    test("covers prompt templates", () {
      const word = PromptTemplate(id: "w", name: "单词", text: "Define <word>");
      final added = _base.putPrompt(word);
      expect(zh(_base, added), ["新增提示词模板“单词”"]);
      expect(zh(added, _base), ["删除提示词模板“单词”"]);
      const next = PromptTemplate(id: "w", name: "德语单词", text: "<word>");
      expect(zh(added, added.putPrompt(next)), [
        "提示词模板“单词”改名为“德语单词”",
        "修改提示词模板“德语单词”",
      ]);
    });

    test("adds the label only to shared names", () {
      final from = Library(
        dictionaries: [
          _dict("a", "PONS", label: "德英"),
          _dict("b", "PONS", label: "英德"),
        ],
      );
      expect(zh(from, from.removeDictionary("b")), ["删除 PONS · 英德"]);
    });

    test("covers names, switches, order and rules", () {
      final preset = _base.presets.single;
      Library with_(Preset p) => _base.updatePreset(p);
      expect(zh(_base, with_(preset.copyWith(dictionaryIds: ["b", "a"]))), [
        "调整“德语查句”里的顺序",
      ]);
      expect(zh(_base, with_(preset.copyWith(dictionaryIds: ["a"]))), [
        "“德语查句”去掉 Gemini",
      ]);
      expect(zh(_base, with_(preset.copyWith(name: "查句", enabled: false))), [
        "预设“德语查句”改名为“查句”",
        "停用预设“查句”",
      ]);
      expect(
        zh(
          _base,
          with_(
            preset.copyWith(
              rule: const PresetRule(device: PresetDevice.mobile),
            ),
          ),
        ),
        ["修改“德语查句”的适用条件"],
      );
      expect(
        zh(
          _base,
          _base.updateDictionary(
            _base.dictionaries.first.copyWith(enabled: false),
          ),
        ),
        ["停用 Duden"],
      );
      expect(zh(_base, _base.removePreset("p")), ["删除预设“德语查句”"]);
    });
  });

  test("commit messages list what the subject has no room for", () {
    expect(
      syncCommitMessage(tag: "[PC]", changes: ["删除 A", "新增 B"], chinese: true),
      "[PC] 删除 A；新增 B",
    );
    final many = [for (var i = 0; i < 9; i++) "修改 Dictionary $i 的 CSS"];
    final message = syncCommitMessage(
      tag: "[PC]",
      changes: many,
      chinese: true,
    );
    expect(message.split("\n").first, contains("等 9 处改动"));
    for (final change in many) {
      expect(message, contains("- $change"));
    }
  });

  SyncVersion version(String sha, Library library) => SyncVersion(
    repo: "u/r",
    branch: "main",
    sha: sha,
    message: "[PC · Desk] x",
    date: DateTime.utc(2026),
    library: library,
  );

  test("status tells which side changed", () {
    final mine = _base.removeDictionary("b");
    final theirs = _base.removeDictionary("c");
    final base = version("1", _base);
    SyncStatus status(Library local, {SyncVersion? base, Library? remote}) =>
        syncStatusOf(
          local: local,
          base: base,
          remote: remote == null ? null : version("2", remote),
        );
    expect(status(_base, base: base, remote: _base), SyncStatus.synced);
    expect(status(mine, base: base, remote: _base), SyncStatus.ahead);
    expect(status(_base, base: base, remote: theirs), SyncStatus.behind);
    expect(status(mine, base: base, remote: theirs), SyncStatus.diverged);
    expect(status(mine, base: base, remote: mine), SyncStatus.synced);
    expect(status(mine, remote: theirs), SyncStatus.unlinked);
    expect(status(mine, remote: mine), SyncStatus.synced);
    expect(status(mine, base: base), SyncStatus.ahead);
  });

  test("the record survives a restart and keeps three backups", () async {
    final folder = await Directory.systemTemp.createTemp("sync_record");
    addTearDown(() => folder.delete(recursive: true));
    var record = SyncRecord.empty.withBase(version("abc", _base));
    for (var i = 1; i <= 4; i++) {
      record = record.withBackup(
        LibraryBackup(savedAt: DateTime.utc(2026, 1, i), library: _base),
      );
    }
    await FileSyncRecordStore.inDirectory(folder).save(record);
    final back = await FileSyncRecordStore.inDirectory(folder).load();
    expect(back.base!.sha, "abc");
    expect(back.base!.device, "PC · Desk");
    expect(sameLibrary(back.base!.library, _base), isTrue);
    expect(back.backups.map((b) => b.savedAt.day), [4, 3, 2]);
  });

  group("SyncPage", () {
    late List<(GitHubCommit, Library)> versions;

    Future<ProviderContainer> open(
      WidgetTester tester, {
      required Library local,
      Library? base,
      required Library remote,
    }) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      versions = [
        (
          GitHubCommit(
            sha: "sha1000000",
            message: "[PC · Desk] first",
            date: DateTime.utc(2026),
          ),
          base ?? remote,
        ),
        if (base != null && !sameLibrary(base, remote))
          (
            GitHubCommit(
              sha: "sha2000000",
              message: "[PC · Desk] second",
              date: DateTime.utc(2026),
            ),
            remote,
          ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            githubSyncConfigStoreProvider.overrideWithValue(
              MemoryGitHubSyncConfigStore(
                const GitHubSyncConfig(repo: "u/r", token: "t"),
              ),
            ),
            githubSyncClientProvider.overrideWithValue(
              (config) => _FakeClient(config, versions),
            ),
            initialLibraryProvider.overrideWithValue(local),
            initialSyncRecordProvider.overrideWithValue(
              SyncRecord(
                base: base == null ? null : version("sha1000000", base),
              ),
            ),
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
      return ProviderScope.containerOf(tester.element(find.byType(SyncPage)));
    }

    Finder filled(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.bySubtype<FilledButton>(),
    );

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    final mine = _base.removeDictionary("b");
    final theirs = _base.removeDictionary("c");

    testWidgets("ahead: push stands out and records the changes", (
      tester,
    ) async {
      final c = await open(tester, local: mine, base: _base, remote: _base);
      expect(find.text("本机有改动，还没推送"), findsOneWidget);
      expect(find.text("• 删除 Gemini"), findsOneWidget);
      expect(filled("githubPushBtn"), findsOneWidget);
      expect(filled("githubPullBtn"), findsNothing);
      await tap(tester, "githubPushBtn");
      expect(versions.last.$1.message, endsWith("删除 Gemini"));
      expect(c.read(syncStatusProvider), SyncStatus.synced);
      expect(c.read(syncRecordProvider).base!.sha, versions.last.$1.sha);
    });

    testWidgets("behind: pull stands out and keeps a backup", (tester) async {
      final c = await open(tester, local: _base, base: _base, remote: theirs);
      expect(find.text("GitHub 有新版本"), findsOneWidget);
      expect(filled("githubPullBtn"), findsOneWidget);
      expect(filled("githubPushBtn"), findsNothing);
      await tap(tester, "githubPullBtn");
      expect(sameLibrary(c.read(libraryProvider), theirs), isTrue);
      expect(c.read(syncStatusProvider), SyncStatus.synced);
      expect(
        sameLibrary(c.read(syncRecordProvider).backups.single.library, _base),
        isTrue,
      );
    });

    testWidgets("pushing over a newer version asks first", (tester) async {
      final c = await open(tester, local: _base, base: _base, remote: theirs);
      await tap(tester, "githubPushBtn");
      expect(find.byKey(const ValueKey("syncUseLocal")), findsOneWidget);
      expect(versions.length, 2);
      await tester.tap(find.text("取消"));
      await tester.pumpAndSettle();
      expect(versions.length, 2);
      expect(c.read(syncStatusProvider), SyncStatus.behind);
    });

    testWidgets("both changed: either side can stay", (tester) async {
      var c = await open(tester, local: mine, base: _base, remote: theirs);
      expect(find.text("两边都有改动"), findsOneWidget);
      await tap(tester, "githubPullBtn");
      expect(sameLibrary(c.read(libraryProvider), mine), isTrue);
      await tap(tester, "syncUseRemote");
      expect(sameLibrary(c.read(libraryProvider), theirs), isTrue);
      expect(versions.length, 2);

      // The replaced local version comes back from its backup.
      await tester.tap(find.text("恢复"));
      await tester.pumpAndSettle();
      await tap(tester, "syncConfirmReplace");
      expect(sameLibrary(c.read(libraryProvider), mine), isTrue);
      expect(c.read(syncStatusProvider), SyncStatus.ahead);

      await tester.pumpWidget(const SizedBox());
      c = await open(tester, local: mine, base: _base, remote: theirs);
      await tap(tester, "githubPushBtn");
      await tap(tester, "syncUseLocal");
      expect(versions.length, 3);
      expect(sameLibrary(versions.last.$2, mine), isTrue);
      expect(sameLibrary(c.read(libraryProvider), mine), isTrue);
    });

    testWidgets("first use links equal sides and asks about others", (
      tester,
    ) async {
      var c = await open(tester, local: _base, remote: _base);
      expect(c.read(syncRecordProvider).base!.sha, "sha1000000");
      expect(find.text("已是最新"), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      c = await open(tester, local: mine, remote: theirs);
      expect(find.text("还没有同步记录"), findsOneWidget);
      expect(find.text("本机和 GitHub 相比"), findsOneWidget);
      await tap(tester, "githubPushBtn");
      expect(find.byKey(const ValueKey("syncUseRemote")), findsOneWidget);
      expect(versions.length, 1);
    });

    testWidgets("a restored version waits to be pushed", (tester) async {
      final c = await open(tester, local: theirs, base: _base, remote: theirs);
      await tap(tester, "githubVersionsBtn");
      await tester.tap(find.text("还原此版本").last);
      await tester.pumpAndSettle();
      await tap(tester, "syncConfirmReplace");
      expect(sameLibrary(c.read(libraryProvider), _base), isTrue);
      expect(c.read(syncStatusProvider), SyncStatus.ahead);
    });
  });
}
