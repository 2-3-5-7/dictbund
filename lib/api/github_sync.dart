// Manual push/pull sync against a private GitHub repository using the GitHub
// REST API. Every push creates one atomic commit containing library.json (and
// optionally history.json + api_cache.json), so recent commits correspond 1:1
// to pushes and any earlier commit can be restored and re-pushed as a new commit.

import "dart:async";
import "dart:convert";
import "dart:io";

import "package:dictbund/data/api_cache.dart";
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
    } on FormatException {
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
  Future<List<GitHubCommit>> listCommits({int limit = 5}) async {
    _requireConfig();
    final repo = config.normalizedRepo;
    final branch = Uri.encodeQueryComponent(config.normalizedBranch);
    final res = await _request(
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
  }

  /// Pushes [library] (and optionally [history] and [apiCache]) as a single
  /// atomic commit on the configured branch. Returns the new commit SHA.
  Future<String> push({
    required Library library,
    LookupHistory? history,
    ApiCache? apiCache,
    String? message,
  }) async {
    _requireConfig();
    final repo = config.normalizedRepo;
    final branch = config.normalizedBranch;
    final files = <String, String>{
      libraryFile: library.encode(),
      if (history != null) historyFile: history.encode(),
      if (apiCache != null) apiCacheFile: apiCache.encode(),
    };
    final parts = [
      "${library.dictionaries.length} dicts",
      "${library.presets.length} presets",
      if (history != null) "${history.length} history",
      if (apiCache != null) "${apiCache.length} cache",
    ];
    final commitMessage = (message != null && message.trim().isNotEmpty)
        ? message.trim()
        : "DictBund sync (${parts.join(", ")})";

    final refPath = "/repos/$repo/git/ref/heads/${Uri.encodeComponent(branch)}";
    final refRes = await _request("GET", refPath);

    // Brand-new empty repository: bootstrap branch with Contents API first.
    if (refRes.status == 404 || refRes.status == 409) {
      final firstSha = await _putSingleContent(
        repo: repo,
        branch: branch,
        path: libraryFile,
        content: files[libraryFile]!,
        message: commitMessage,
      );
      if (files.length == 1) return firstSha;
      // Now that the branch exists, commit remaining files atomically on top.
      return _commitOnHead(
        repo: repo,
        branch: branch,
        headSha: firstSha,
        files: files,
        message: commitMessage,
      );
    }

    _checkStatus(refRes);
    final refJson = _decodeMap(refRes.body);
    final headSha = (refJson["object"] as Map?)?["sha"] as String? ?? "";
    if (headSha.isEmpty) {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }
    return _commitOnHead(
      repo: repo,
      branch: branch,
      headSha: headSha,
      files: files,
      message: commitMessage,
    );
  }

  Future<String> _commitOnHead({
    required String repo,
    required String branch,
    required String headSha,
    required Map<String, String> files,
    required String message,
  }) async {
    // 1. Read base tree SHA of current HEAD commit.
    final headCommitRes = await _request(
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

    // 3. Create one atomic commit pointing to the new tree.
    final commitRes = await _request(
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
      "PATCH",
      "/repos/$repo/git/refs/heads/${Uri.encodeComponent(branch)}",
      body: {"sha": newCommitSha},
    );
    _checkStatus(patchRes);
    return newCommitSha;
  }

  Future<String> _putSingleContent({
    required String repo,
    required String branch,
    required String path,
    required String content,
    required String message,
  }) async {
    final putRes = await _request(
      "PUT",
      "/repos/$repo/contents/$path",
      body: {
        "message": message,
        "branch": branch,
        "content": base64Encode(utf8.encode(content)),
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
  }) async {
    _requireConfig();
    final effectiveRef = (ref != null && ref.trim().isNotEmpty)
        ? ref.trim()
        : config.normalizedBranch;

    final libRaw = await _readRawFile(
      libraryFile,
      ref: effectiveRef,
      required: true,
    );
    final Library library;
    try {
      library = Library.decode(libRaw!);
    } on FormatException {
      throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
    }

    LookupHistory? history;
    ApiCache? apiCache;
    if (includeHistoryAndCache) {
      final histRaw = await _readRawFile(
        historyFile,
        ref: effectiveRef,
        required: false,
      );
      if (histRaw != null) {
        try {
          history = LookupHistory.decode(histRaw);
        } on FormatException {
          throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
        }
      }
      final cacheRaw = await _readRawFile(
        apiCacheFile,
        ref: effectiveRef,
        required: false,
      );
      if (cacheRaw != null) {
        try {
          apiCache = ApiCache.decode(cacheRaw);
        } on FormatException {
          throw const GitHubSyncException(GitHubSyncErrorKind.invalidData);
        }
      }
    }

    return GitHubPullResult(
      library: library,
      history: history,
      apiCache: apiCache,
      ref: effectiveRef,
    );
  }

  Future<String?> _readRawFile(
    String path, {
    required String ref,
    required bool required,
  }) async {
    final repo = config.normalizedRepo;
    final queryRef = Uri.encodeQueryComponent(ref);
    final res = await _request(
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

  Future<({int status, String body})> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    String accept = "application/vnd.github+json",
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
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
      return (status: reply.statusCode, body: text);
    } on TimeoutException {
      throw const GitHubSyncException(GitHubSyncErrorKind.network);
    } on IOException {
      throw const GitHubSyncException(GitHubSyncErrorKind.network);
    } finally {
      client.close(force: true);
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
