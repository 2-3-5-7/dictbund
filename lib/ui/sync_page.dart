// Local plain JSON export / overwrite import and manual GitHub private repo
// push/pull with historical commit rollback.

import "dart:async";
import "dart:io";

import "package:dictbund/api/github_sync.dart";
import "package:dictbund/data/app_log.dart";
import "package:dictbund/data/backup.dart";
import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:file_selector/file_selector.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

Future<void> openSyncPage(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SyncPage()));

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  late final _configStore = ref.read(githubSyncConfigStoreProvider);
  final _repo = TextEditingController();
  final _branch = TextEditingController(text: "main");
  final _token = TextEditingController();
  bool _includeExtrasLocal = false;
  bool _includeExtrasGitHub = false;
  bool _obscureToken = true;
  bool _busy = false;
  bool _hydrating = true;
  bool _configDirty = false;
  Timer? _configTimer;
  List<GitHubCommit>? _commits;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_repo, _branch, _token]) {
      c.addListener(_onConfigChanged);
    }
    unawaited(_loadConfig());
  }

  @override
  void dispose() {
    _configTimer?.cancel();
    if (_configDirty) {
      _flushConfig();
    }
    for (final c in [_repo, _branch, _token]) {
      c.removeListener(_onConfigChanged);
      c.dispose();
    }
    super.dispose();
  }

  void _onConfigChanged() {
    if (_hydrating) return;
    _configDirty = true;
    _configTimer?.cancel();
    _configTimer = Timer(const Duration(milliseconds: 350), _flushConfig);
  }

  void _flushConfig() {
    if (!_configDirty) return;
    final config = _currentConfig();
    if (!config.isValid &&
        (config.repo.isNotEmpty || config.token.isNotEmpty)) {
      return;
    }
    _configDirty = false;
    unawaited(_configStore.save(config));
  }

  Future<void> _loadConfig() async {
    _hydrating = true;
    try {
      final config = await _configStore.load();
      if (!mounted) return;
      _repo.text = config.repo;
      _branch.text = config.normalizedBranch;
      _token.text = config.token;
    } catch (_) {
      // Secure storage unavailable; fields remain editable.
    } finally {
      _hydrating = false;
    }
  }

  GitHubSyncConfig _currentConfig() => GitHubSyncConfig(
    repo: _repo.text.trim(),
    branch: _branch.text.trim().isEmpty ? "main" : _branch.text.trim(),
    token: _token.text.trim(),
  );

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    String two(int v) => v.toString().padLeft(2, "0");
    return "${local.year}-${two(local.month)}-${two(local.day)} "
        "${two(local.hour)}:${two(local.minute)}";
  }

  String _describeBackup(
    int dicts,
    int presets,
    int? historyCount,
    int? cacheCount,
  ) {
    final chinese = Localizations.localeOf(context).languageCode == "zh";
    if (chinese) {
      return [
        "$dicts 本词典",
        "$presets 个预设",
        if (historyCount != null) "$historyCount 条查词历史",
        if (cacheCount != null) "$cacheCount 条 AI 缓存",
      ].join("、");
    }
    return [
      "$dicts dictionaries",
      "$presets presets",
      if (historyCount != null) "$historyCount history entries",
      if (cacheCount != null) "$cacheCount cached AI replies",
    ].join(", ");
  }

  String _errorMessage(Strings s, GitHubSyncException e) => switch (e.kind) {
    GitHubSyncErrorKind.invalidConfig => s.githubErrConfig,
    GitHubSyncErrorKind.auth => s.githubErrAuth,
    GitHubSyncErrorKind.notFound => s.githubErrNotFound,
    GitHubSyncErrorKind.network => s.githubErrNetwork,
    GitHubSyncErrorKind.invalidData => s.githubErrData,
    GitHubSyncErrorKind.http => "GitHub HTTP ${e.statusCode ?? ""}".trim(),
  };

  void _failed(Object err, String message) {
    AppLog.instance.error("sync", message, err);
    if (mounted) setState(() => _error = message);
  }

  Future<void> _exportLocal(Strings s) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bundle = BackupBundle(
        library: ref.read(libraryProvider),
        history: _includeExtrasLocal ? ref.read(historyProvider) : null,
        apiCache: _includeExtrasLocal ? ref.read(apiCacheProvider) : null,
        exportedAt: DateTime.now().toUtc(),
      );
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, "0");
      final suggested =
          "dictbund-backup-${now.year}${two(now.month)}${two(now.day)}.json";
      String? targetPath;
      try {
        final location = await getSaveLocation(
          suggestedName: suggested,
          acceptedTypeGroups: const [
            XTypeGroup(label: "JSON", extensions: ["json"]),
          ],
        );
        targetPath = location?.path;
      } on UnimplementedError {
        final dir = await getDirectoryPath();
        if (dir != null) targetPath = p.join(dir, suggested);
      }
      if (targetPath == null || targetPath.isEmpty) return;
      await File(targetPath).writeAsString(bundle.encode(), flush: true);
      if (mounted) tell(context, s.exportSuccess);
    } catch (err) {
      _failed(err, s.exportFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importLocal(Strings s) async {
    if (_busy) return;
    setState(() => _error = null);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: "JSON", extensions: ["json"]),
        ],
      );
      if (file == null || !mounted) return;
      final bundle = BackupBundle.decode(await file.readAsString());
      if (!mounted) return;
      final summary = _describeBackup(
        bundle.library.dictionaries.length,
        bundle.library.presets.length,
        bundle.history?.length,
        bundle.apiCache?.length,
      );
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(s.importConfirmTitle),
          content: Text(s.importConfirmMessage(summary)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(s.localImport),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() => _busy = true);
      await ref.read(libraryProvider.notifier).change((_) => bundle.library);
      if (bundle.history != null) {
        await ref.read(historyProvider.notifier).change((_) => bundle.history!);
      }
      if (bundle.apiCache != null) {
        await ref
            .read(apiCacheProvider.notifier)
            .change((_) => bundle.apiCache!);
      }
      if (mounted) tell(context, s.importSuccess);
    } on FormatException {
      if (mounted) setState(() => _error = s.importInvalid);
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pushGitHub(Strings s) async {
    if (_busy) return;
    final config = _currentConfig();
    if (!config.isValid) {
      setState(() => _error = s.githubErrConfig);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(githubSyncConfigStoreProvider).save(config);
      final androidName = await AndroidBridge.instance.getDeviceName();
      final deviceTag = buildSyncDeviceTag(
        hostOrModel: androidName.isNotEmpty ? androidName : null,
      );
      final library = ref.read(libraryProvider);
      final history = _includeExtrasGitHub ? ref.read(historyProvider) : null;
      final apiCache = _includeExtrasGitHub ? ref.read(apiCacheProvider) : null;
      final client = GitHubSyncClient(config);
      final commitMessage = client.formatCommitMessage(
        library: library,
        history: history,
        apiCache: apiCache,
        deviceTag: deviceTag,
      );
      final result = await client.push(
        library: library,
        history: history,
        apiCache: apiCache,
        message: commitMessage,
      );
      if (!mounted) return;
      if (result.unchanged) {
        tell(context, s.githubPushUpToDate);
      } else {
        final created = GitHubCommit(
          sha: result.sha,
          message: result.message,
          date: DateTime.now().toUtc(),
        );
        setState(() {
          final existing = _commits ?? const <GitHubCommit>[];
          _commits = [
            created,
            ...existing.where((c) => c.sha != result.sha),
          ].take(5).toList();
        });
        tell(context, s.githubPushDone(result.shortSha));
      }
    } on GitHubSyncException catch (e) {
      if (mounted) setState(() => _error = _errorMessage(s, e));
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadVersions(Strings s) async {
    if (_busy) return;
    final config = _currentConfig();
    if (!config.isValid) {
      setState(() => _error = s.githubErrConfig);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(githubSyncConfigStoreProvider).save(config);
      final commits = await GitHubSyncClient(config).listCommits(limit: 5);
      if (mounted) setState(() => _commits = commits);
    } on GitHubSyncException catch (e) {
      if (mounted) setState(() => _error = _errorMessage(s, e));
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pullGitHub(
    Strings s, {
    String? commitSha,
    String? label,
  }) async {
    if (_busy) return;
    final config = _currentConfig();
    if (!config.isValid) {
      setState(() => _error = s.githubErrConfig);
      return;
    }
    final displayRef = label ?? config.normalizedBranch;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.githubPullConfirmTitle(displayRef)),
        content: Text(s.githubPullConfirmNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(
              commitSha == null ? s.githubPullLatest : s.githubRestore,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(githubSyncConfigStoreProvider).save(config);
      final result = await GitHubSyncClient(config)
          .pull(ref: commitSha, includeHistoryAndCache: _includeExtrasGitHub);
      await ref.read(libraryProvider.notifier).change((_) => result.library);
      if (result.history != null) {
        await ref.read(historyProvider.notifier).change((_) => result.history!);
      }
      if (result.apiCache != null) {
        await ref
            .read(apiCacheProvider.notifier)
            .change((_) => result.apiCache!);
      }
      if (mounted) {
        tell(
          context,
          commitSha == null ? s.githubPullDone : s.githubRestoredHint,
        );
      }
    } on GitHubSyncException catch (e) {
      if (mounted) setState(() => _error = _errorMessage(s, e));
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: SectionHeader(title: text),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.syncTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  heading(s.localBackupTitle),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CheckboxListTile(
                            key: const ValueKey("localIncludeExtras"),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(s.includeHistoryAndCache),
                            subtitle: Text(s.includeHistoryAndCacheHelp),
                            value: _includeExtrasLocal,
                            onChanged: _busy
                                ? null
                                : (v) => setState(
                                    () => _includeExtrasLocal = v ?? false,
                                  ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                key: const ValueKey("localExportBtn"),
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_exportLocal(s)),
                                icon: const Icon(
                                  Icons.file_upload_outlined,
                                  size: 18,
                                ),
                                label: Text(s.localExport),
                              ),
                              OutlinedButton.icon(
                                key: const ValueKey("localImportBtn"),
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_importLocal(s)),
                                icon: const Icon(
                                  Icons.file_download_outlined,
                                  size: 18,
                                ),
                                label: Text(s.localImport),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  heading(s.githubTitle),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey("githubRepoField"),
                            controller: _repo,
                            decoration: InputDecoration(
                              labelText: s.githubRepo,
                              helperText: s.githubRepoHelp,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            key: const ValueKey("githubBranchField"),
                            controller: _branch,
                            decoration: InputDecoration(
                              labelText: s.githubBranch,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            key: const ValueKey("githubTokenField"),
                            controller: _token,
                            obscureText: _obscureToken,
                            decoration: InputDecoration(
                              labelText: s.githubToken,
                              helperText: s.githubTokenHelp,
                              helperMaxLines: 3,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureToken
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 19,
                                ),
                                onPressed: () => setState(
                                  () => _obscureToken = !_obscureToken,
                                ),
                              ),
                            ),
                          ),
                          const Divider(height: 28),
                          CheckboxListTile(
                            key: const ValueKey("githubIncludeExtras"),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(s.includeHistoryAndCache),
                            subtitle: Text(s.includeHistoryAndCacheHelp),
                            value: _includeExtrasGitHub,
                            onChanged: _busy
                                ? null
                                : (v) => setState(
                                    () => _includeExtrasGitHub = v ?? false,
                                  ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                key: const ValueKey("githubPushBtn"),
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_pushGitHub(s)),
                                icon: const Icon(
                                  Icons.cloud_upload_outlined,
                                  size: 18,
                                ),
                                label: Text(s.githubPush),
                              ),
                              OutlinedButton.icon(
                                key: const ValueKey("githubPullBtn"),
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_pullGitHub(s)),
                                icon: const Icon(
                                  Icons.cloud_download_outlined,
                                  size: 18,
                                ),
                                label: Text(s.githubPullLatest),
                              ),
                              TextButton.icon(
                                key: const ValueKey("githubVersionsBtn"),
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_loadVersions(s)),
                                icon: const Icon(Icons.history, size: 18),
                                label: Text(s.githubLoadVersions),
                              ),
                            ],
                          ),
                          if (_commits case final commits?) ...[
                            const Divider(height: 24),
                            Text(
                              s.githubVersionsTitle,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: palette.inkSoft,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (commits.isEmpty)
                              Text(
                                s.githubNoVersions,
                                style: theme.textTheme.bodySmall,
                              )
                            else
                              for (final (i, c) in commits.indexed)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Row(
                                    children: [
                                      if (i == 0) ...[
                                        Container(
                                          margin: const EdgeInsets.only(
                                            right: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            s.githubLatestTag,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: palette.accent,
                                            ),
                                          ),
                                        ),
                                      ],
                                      Expanded(
                                        child: Text(
                                          c.message,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    "${_formatDate(c.date)} · ${c.shortSha}",
                                  ),
                                  trailing: TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => unawaited(
                                            _pullGitHub(
                                              s,
                                              commitSha: c.sha,
                                              label: c.shortSha,
                                            ),
                                          ),
                                    child: Text(s.githubRestore),
                                  ),
                                ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
