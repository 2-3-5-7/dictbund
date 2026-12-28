// Manual push/pull sync against a private GitHub repository using the GitHub
// REST API. Every push creates one atomic commit containing library.json (and
// optionally history.json + api_cache.json), so recent commits correspond 1:1
// to pushes and any earlier commit can be restored and re-pushed as a new commit.

import "dart:async";
import "dart:convert";
import "dart:io";

import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/app_log.dart";
import "package:dictbund/data/history.dart";
import "package:dictbund/data/library.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";

final githubSyncConfigStoreProvider = Provider<GitHubSyncConfigStore>(
  (_) => SecureGitHubSyncConfigStore(),
);

class GitHubSyncConfig {
  /// Repository in `owner/repo` format (e.g. `2-3-5-7/dictbund-sync`).
  final String repo;

  /// Target branch name (defaults to `main`).
  final String branch;

  /// Fine-grained personal access token with Contents read/write on [repo].
  final String token;

  const GitHubSyncConfig({
    this.repo = "",
    this.branch = "main",
    this.token = "",
  });

  String get normalizedRepo => repo.trim().replaceAll(RegExp(r"^/+|/+$"), "");
  String get normalizedBranch => branch.trim().isEmpty ? "main" : branch.trim();

  static final _repoPattern = RegExp(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$");

  bool get isValid =>
      _repoPattern.hasMatch(normalizedRepo) &&
      normalizedBranch.isNotEmpty &&
      token.trim().isNotEmpty;

  GitHubSyncConfig copyWith({String? repo, String? branch, String? token}) =>
      GitHubSyncConfig(
        repo: repo ?? this.repo,
        branch: branch ?? this.branch,
        token: token ?? this.token,
      );
}

abstract interface class GitHubSyncConfigStore {
  Future<GitHubSyncConfig> load();
  Future<void> save(GitHubSyncConfig config);
}

class SecureGitHubSyncConfigStore implements GitHubSyncConfigStore {
  final _storage = const FlutterSecureStorage(
    wOptions: WindowsOptions(useBackwardCompatibility: false),
  );
  static const _key = "dictbund.sync.github";

  @override
  Future<GitHubSyncConfig> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return const GitHubSyncConfig();
    try {
      final json = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return GitHubSyncConfig(
        repo: json["repo"] as String? ?? "",
        branch: json["branch"] as String? ?? "main",
        token: json["token"] as String? ?? "",
      );
    } catch (_) {
      return const GitHubSyncConfig();
    }
  }

  @override
  Future<void> save(GitHubSyncConfig config) async {
    if (config.repo.trim().isEmpty && config.token.trim().isEmpty) {
      await _storage.delete(key: _key);
      return;
    }
    await _storage.write(
      key: _key,
      value: jsonEncode({
        "repo": config.normalizedRepo,
        "branch": config.normalizedBranch,
        "token": config.token.trim(),
      }),
    );
  }
}

class MemoryGitHubSyncConfigStore implements GitHubSyncConfigStore {
  GitHubSyncConfig config;

  MemoryGitHubSyncConfigStore([this.config = const GitHubSyncConfig()]);

  @override
  Future<GitHubSyncConfig> load() async => config;

  @override
  Future<void> save(GitHubSyncConfig config) async => this.config = config;
}

class GitHubCommit {
  final String sha;
  final String message;
  final DateTime date;

  const GitHubCommit({
    required this.sha,
    required this.message,
    required this.date,
  });

  String get shortSha => sha.length > 7 ? sha.substring(0, 7) : sha;
}

class GitHubPushResult {
  final String sha;
  final bool unchanged;
  final String message;

  const GitHubPushResult({
    required this.sha,
    required this.unchanged,
    required this.message,
  });

  String get shortSha => sha.length > 7 ? sha.substring(0, 7) : sha;
}

class GitHubPullResult {
  final Library library;
  final LookupHistory? history;
  final ApiCache? apiCache;
  final String? ref;

  const GitHubPullResult({
    required this.library,
    this.history,
    this.apiCache,
    this.ref,
  });
}

enum GitHubSyncErrorKind {
  invalidConfig,
  auth,
  notFound,
  network,
  invalidData,
  http,
}

class GitHubSyncException implements Exception {
  final GitHubSyncErrorKind kind;
  final int? statusCode;
  final String? detail;

  const GitHubSyncException(this.kind, {this.statusCode, this.detail});

  @override
  String toString() =>
      "GitHubSyncException($kind, status=$statusCode, detail=$detail)";
}

/// Formats a concise device tag for GitHub sync commit messages, e.g.
/// `[PC · DESKTOP-ABC]` or `[Android · Xiaomi 14]`.
String buildSyncDeviceTag({String? operatingSystem, String? hostOrModel}) {
  final os = (operatingSystem ?? Platform.operatingSystem).toLowerCase();
  final platformLabel = switch (os) {
    "windows" => "PC",
    "android" => "Android",
    "ios" => "iOS",
    "macos" => "macOS",
    "linux" => "Linux",
    _ => os.isEmpty ? "Device" : os,
  };
  final rawName =
      (hostOrModel ??
              (os == "android" || os == "ios" ? "" : Platform.localHostname))
          .trim()
          .replaceAll(RegExp(r"[\r\n\[\]]+"), " ")
          .replaceAll(RegExp(r"\s+"), " ");
  final ignore =
      rawName.isEmpty ||
      rawName.toLowerCase() == "localhost" ||
      rawName.toLowerCase() == "localhost.localdomain";
  return ignore ? "[$platformLabel]" : "[$platformLabel · $rawName]";
}

class GitHubSyncClient {
  static const libraryFile = "library.json";
  static const historyFile = "history.json";
  static const apiCacheFile = "api_cache.json";

  final GitHubSyncConfig config;
  final String apiBase;

  GitHubSyncClient(this.config, {this.apiBase = "https://api.github.com"});

  void _requireConfig() {
    if (!config.isValid) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidConfig);
    }
  }

  /// Lists the most recent commits on the configured branch (latest first).
  Future<List<GitHubCommit>> listCommits({int limit = 5}) => _withClient((
    client,
  ) async {
    _requireConfig();
    final repo = config.normalizedRepo;
    final branch = Uri.encodeQueryComponent(config.normalizedBranch);
    final res = await _request(
      client,
      "GET",
      "/repos/$repo/commits?sha=$branch&per_page=$limit",
    );
    if (res.status == 409 || res.status == 404) return const [];
    _checkStatus(res);
    final decoded = _decodeJson(res.body);
    if (decoded is! List) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }
    final commits = <GitHubCommit>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final sha = item["sha"] as String? ?? "";
      final commit = item["commit"] as Map?;
      final message = (commit?["message"] as String? ?? "").split("\n").first;
      final committer = commit?["committer"] as Map?;
      final author = commit?["author"] as Map?;
      final rawDate =
          committer?["date"] as String? ?? author?["date"] as String? ?? "";
      if (sha.isEmpty) continue;
      commits.add(
        GitHubCommit(
          sha: sha,
          message: message,
          date: DateTime.tryParse(rawDate)?.toUtc() ?? DateTime.now().toUtc(),
        ),
      );
    }
    return commits;
  });

  /// Formats the default commit message for [push].
  String formatCommitMessage({
    required Library library,
    LookupHistory? history,
    ApiCache? apiCache,
    String? message,
    String? deviceTag,
  }) {
    if (message != null && message.trim().isNotEmpty) return message.trim();
    final parts = [
      "${library.dictionaries.length} dicts",
      "${library.presets.length} presets",
      if (history != null) "${history.length} history",
      if (apiCache != null) "${apiCache.length} cache",
    ];
    final tag = (deviceTag != null && deviceTag.trim().isNotEmpty)
        ? deviceTag.trim()
        : buildSyncDeviceTag();
    return "$tag DictBund sync (${parts.join(", ")})";
  }

  /// Pushes [library] (and optionally [history] and [apiCache]) as a single
  /// atomic commit on the configured branch. When the remote files already
  /// hold the same content, makes no commit and returns `unchanged: true`.
  Future<GitHubPushResult> push({
    required Library library,
    LookupHistory? history,
    ApiCache? apiCache,
    String? message,
    String? deviceTag,
  }) => _withClient((client) async {
    _requireConfig();
    final sw = Stopwatch()..start();
    final repo = config.normalizedRepo;
    final branch = config.normalizedBranch;
    final files = <String, String>{
      libraryFile: library.encode(),
      if (history != null) historyFile: history.encode(),
      if (apiCache != null) apiCacheFile: apiCache.encode(),
    };
    final commitMessage = formatCommitMessage(
      library: library,
      history: history,
      apiCache: apiCache,
      message: message,
      deviceTag: deviceTag,
    );
    AppLog.instance.info(
      "sync",
      "Push start ($repo@$branch, files=${files.length})",
    );

    // Fast path for the common case (library.json only): 2 keep-alive calls
    // via Contents API (or just 1 GET if remote content is already identical).
    if (files.length == 1) {
      final metaRes = await _request(
        client,
        "GET",
        "/repos/$repo/contents/$libraryFile?ref=${Uri.encodeQueryComponent(branch)}",
      );
      String? existingSha;
      if (metaRes.status == 200) {
        final meta = _decodeMap(metaRes.body);
        existingSha = meta["sha"] as String?;
        final remoteBase64 = meta["content"] as String?;
        if (remoteBase64 != null && remoteBase64.isNotEmpty) {
          try {
            final cleaned = remoteBase64.replaceAll(RegExp(r"\s+"), "");
            final remoteText = utf8.decode(base64Decode(cleaned));
            if (remoteText == files[libraryFile]) {
              AppLog.instance.info(
                "sync",
                "Push skipped (unchanged) in ${sw.elapsedMilliseconds}ms",
              );
              return GitHubPushResult(
                sha: "",
                unchanged: true,
                message: commitMessage,
              );
            }
          } catch (_) {
            // Fall through and upload if remote content couldn't be decoded.
          }
        }
      } else if (metaRes.status != 404 && metaRes.status != 409) {
        _checkStatus(metaRes);
      }
      final sha = await _putSingleContent(
        client: client,
        repo: repo,
        branch: branch,
        path: libraryFile,
        content: files[libraryFile]!,
        message: commitMessage,
        existingSha: existingSha,
      );
      AppLog.instance.info(
        "sync",
        "Push done ($sha) in ${sw.elapsedMilliseconds}ms",
      );
      return GitHubPushResult(
        sha: sha,
        unchanged: false,
        message: commitMessage,
      );
    }

    final refPath = "/repos/$repo/git/ref/heads/${Uri.encodeComponent(branch)}";
    final refRes = await _request(client, "GET", refPath);

    // Brand-new empty repository: bootstrap branch with Contents API first.
    if (refRes.status == 404 || refRes.status == 409) {
      final firstSha = await _putSingleContent(
        client: client,
        repo: repo,
        branch: branch,
        path: libraryFile,
        content: files[libraryFile]!,
        message: commitMessage,
      );
      // Now that the branch exists, commit remaining files atomically on top.
      final (:sha, unchanged: _) = await _commitOnHead(
        client: client,
        repo: repo,
        branch: branch,
        headSha: firstSha,
        files: files,
        message: commitMessage,
      );
      AppLog.instance.info(
        "sync",
        "Push done ($sha) in ${sw.elapsedMilliseconds}ms",
      );
      return GitHubPushResult(
        sha: sha,
        unchanged: false,
        message: commitMessage,
      );
    }

    _checkStatus(refRes);
    final refJson = _decodeMap(refRes.body);
    final headSha = (refJson["object"] as Map?)?["sha"] as String? ?? "";
    if (headSha.isEmpty) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }
    final (:sha, :unchanged) = await _commitOnHead(
      client: client,
      repo: repo,
      branch: branch,
      headSha: headSha,
      files: files,
      message: commitMessage,
    );
    AppLog.instance.info(
      "sync",
      "Push ${unchanged ? "skipped (unchanged)" : "done ($sha)"} "
          "in ${sw.elapsedMilliseconds}ms",
    );
    return GitHubPushResult(
      sha: sha,
      unchanged: unchanged,
      message: commitMessage,
    );
  });

  Future<({String sha, bool unchanged})> _commitOnHead({
    required HttpClient client,
    required String repo,
    required String branch,
    required String headSha,
    required Map<String, String> files,
    required String message,
  }) async {
    // 1. Read base tree SHA of current HEAD commit.
    final headCommitRes = await _request(
      client,
      "GET",
      "/repos/$repo/git/commits/$headSha",
    );
    _checkStatus(headCommitRes);
    final baseTreeSha =
        (_decodeMap(headCommitRes.body)["tree"] as Map?)?["sha"] as String? ??
        "";
    if (baseTreeSha.isEmpty) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }

    // 2. Create a new tree with all files in one request.
    final treeRes = await _request(
      client,
      "POST",
      "/repos/$repo/git/trees",
      body: {
        "base_tree": baseTreeSha,
        "tree": [
          for (final entry in files.entries)
            {
              "path": entry.key,
              "mode": "100644",
              "type": "blob",
              "content": entry.value,
            },
        ],
      },
    );
    _checkStatus(treeRes);
    final newTreeSha = _decodeMap(treeRes.body)["sha"] as String? ?? "";
    if (newTreeSha.isEmpty) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }

    // A tree is named by its content, so the same name means no change.
    if (newTreeSha == baseTreeSha) return (sha: headSha, unchanged: true);

    // 3. Create one atomic commit pointing to the new tree.
    final commitRes = await _request(
      client,
      "POST",
      "/repos/$repo/git/commits",
      body: {
        "message": message,
        "tree": newTreeSha,
        "parents": [headSha],
      },
    );
    _checkStatus(commitRes);
    final newCommitSha = _decodeMap(commitRes.body)["sha"] as String? ?? "";
    if (newCommitSha.isEmpty) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }

    // 4. Advance branch ref to the new commit.
    final patchRes = await _request(
      client,
      "PATCH",
      "/repos/$repo/git/refs/heads/${Uri.encodeComponent(branch)}",
      body: {"sha": newCommitSha},
    );
    _checkStatus(patchRes);
    return (sha: newCommitSha, unchanged: false);
  }

  Future<String> _putSingleContent({
    required HttpClient client,
    required String repo,
    required String branch,
    required String path,
    required String content,
    required String message,
    String? existingSha,
  }) async {
    final putRes = await _request(
      client,
      "PUT",
      "/repos/$repo/contents/$path",
      body: {
        "message": message,
        "branch": branch,
        "content": base64Encode(utf8.encode(content)),
        if (existingSha != null && existingSha.isNotEmpty) "sha": existingSha,
      },
    );
    _checkStatus(putRes);
    final commitSha =
        (_decodeMap(putRes.body)["commit"] as Map?)?["sha"] as String? ?? "";
    return commitSha;
  }

  /// Pulls `library.json` (and optionally `history.json` & `api_cache.json`)
  /// from [ref] (defaults to the configured branch HEAD, or a historical commit
  /// SHA).
  Future<GitHubPullResult> pull({
    String? ref,
    bool includeHistoryAndCache = false,
  }) => _withClient((client) async {
    _requireConfig();
    final effectiveRef = (ref != null && ref.trim().isNotEmpty)
        ? ref.trim()
        : config.normalizedBranch;

    final libRaw = await _readRawFile(
      client,
      libraryFile,
      ref: effectiveRef,
      required: true,
    );
    final library = _parse(libRaw!, Library.decode);

    LookupHistory? history;
    ApiCache? apiCache;
    if (includeHistoryAndCache) {
      final histRaw = await _readRawFile(
        client,
        historyFile,
        ref: effectiveRef,
        required: false,
      );
      if (histRaw != null) {
        history = _parse(histRaw, LookupHistory.decode);
      }
      final cacheRaw = await _readRawFile(
        client,
        apiCacheFile,
        ref: effectiveRef,
        required: false,
      );
      if (cacheRaw != null) {
        apiCache = _parse(cacheRaw, ApiCache.decode);
      }
    }

    return GitHubPullResult(
      library: library,
      history: history,
      apiCache: apiCache,
      ref: effectiveRef,
    );
  });

  Future<String?> _readRawFile(
    HttpClient client,
    String path, {
    required String ref,
    required bool required,
  }) async {
    final repo = config.normalizedRepo;
    final queryRef = Uri.encodeQueryComponent(ref);
    final res = await _request(
      client,
      "GET",
      "/repos/$repo/contents/$path?ref=$queryRef",
      accept: "application/vnd.github.raw+json",
    );
    if (res.status == 404) {
      if (!required) return null;
      throw const GitHubSyncException(
        GitHubSyncErrorKind.notFound,
        statusCode: 404,
      );
    }
    _checkStatus(res);
    return res.body;
  }

  Future<T> _withClient<T>(Future<T> Function(HttpClient client) action) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      return await action(client);
    } finally {
      client.close(force: true);
    }
  }

  Future<({int status, String body})> _request(
    HttpClient client,
    String method,
    String path, {
    Map<String, Object?>? body,
    String accept = "application/vnd.github+json",
  }) async {
    final sw = Stopwatch()..start();
    try {
      final uri = Uri.parse("$apiBase$path");
      final req = await client.openUrl(method, uri);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, accept);
      req.headers.set(
        HttpHeaders.authorizationHeader,
        "Bearer ${config.token.trim()}",
      );
      req.headers.set("X-GitHub-Api-Version", "2022-11-28");
      req.headers.set(HttpHeaders.userAgentHeader, "DictBund");
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final reply = await req.close().timeout(const Duration(seconds: 45));
      final text = await reply.transform(utf8.decoder).join();
      AppLog.instance.info(
        "sync",
        "$method $path -> ${reply.statusCode} (${sw.elapsedMilliseconds}ms)",
      );
      return (status: reply.statusCode, body: text);
    } on TimeoutException {
      AppLog.instance.warn(
        "sync",
        "$method $path -> timeout (${sw.elapsedMilliseconds}ms)",
      );
      throw const GitHubSyncException(GitHubSyncErrorKind.network);
    } on IOException catch (e) {
      AppLog.instance.warn(
        "sync",
        "$method $path -> IO error (${sw.elapsedMilliseconds}ms): $e",
      );
      throw const GitHubSyncException(GitHubSyncErrorKind.network);
    }
  }

  void _checkStatus(({int status, String body}) res) {
    if (res.status >= 200 && res.status < 300) return;
    if (res.status == 401 || res.status == 403) {
      throw GitHubSyncException(
        GitHubSyncErrorKind.auth,
        statusCode: res.status,
      );
    }
    if (res.status == 404) {
      throw GitHubSyncException(
        GitHubSyncErrorKind.notFound,
        statusCode: res.status,
      );
    }
    throw GitHubSyncException(GitHubSyncErrorKind.http, statusCode: res.status);
  }

  /// Anything wrong with a pulled file, bad JSON or a wrong type inside it.
  T _parse<T>(String text, T Function(String text) decode) {
    try {
      return decode(text);
    } catch (_) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }
  }

  Object? _decodeJson(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }
  }

  Map<String, dynamic> _decodeMap(String text) {
    final decoded = _decodeJson(text);
    if (decoded is! Map) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }
    return decoded.cast<String, dynamic>();
  }
}
