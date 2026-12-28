// Local plain JSON export / overwrite import and manual GitHub private repo
// push/pull with historical commit rollback. Shows which side has changed
// and asks before either one overwrites the other's changes.

import "dart:async";
import "dart:io";

import "package:dictbund/api/github_sync.dart";
import "package:dictbund/data/app_log.dart";
import "package:dictbund/data/backup.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_diff.dart";
import "package:dictbund/data/sync_record.dart";
import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/state/sync_state.dart";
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

/// Filled in until another repository is saved.
const _defaultRepo = "2-3-5-7/dictbund-sync";

enum _Side { local, remote }

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  late final _configStore = ref.read(githubSyncConfigStoreProvider);
  late final _sync = ref.read(syncServiceProvider);
  final _repo = TextEditingController();
  final _token = TextEditingController();
  bool _includeExtrasLocal = false;
  bool _includeExtrasGitHub = false;
  bool _obscureToken = true;
  bool _busy = false;

  /// A question is open, so nothing is under way behind it.
  bool _asking = false;
  bool _hydrating = true;
  bool _configDirty = false;
  bool _checking = false;

  /// Why the last look at GitHub failed.
  String? _checkError;

  /// Counts looks at GitHub, so that a slow one cannot undo a later push.
  int _checkId = 0;
  Timer? _configTimer;
  List<GitHubCommit>? _commits;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_repo, _token]) {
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
    for (final c in [_repo, _token]) {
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
      _repo.text = config.repo.isEmpty ? _defaultRepo : config.repo;
      _token.text = config.token;
    } catch (_) {
      // Secure storage unavailable; fields remain editable.
    } finally {
      _hydrating = false;
    }
    if (mounted) await _check();
  }

  GitHubSyncConfig _currentConfig() =>
      GitHubSyncConfig(repo: _repo.text.trim(), token: _token.text.trim());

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

  bool get _chinese => Localizations.localeOf(context).languageCode == "zh";

  GitHubSyncClient _client(GitHubSyncConfig config) =>
      ref.read(githubSyncClientProvider)(config);

  List<String> _changes(Library from, Library to) =>
      describeLibraryChanges(from, to, chinese: _chinese);

  /// Looks at GitHub without holding up the page.
  Future<void> _check() async {
    final config = _currentConfig();
    if (_busy || !config.isValid) return;
    final id = ++_checkId;
    setState(() {
      _checking = true;
      _checkError = null;
    });
    try {
      final remote = await _sync.fetch(config);
      if (!mounted || id != _checkId) return;
      await _sync.accept(config, remote);
    } catch (err) {
      if (!mounted || id != _checkId) return;
      final s = Strings.of(context);
      final message = err is GitHubSyncException
          ? _errorMessage(s, err)
          : s.syncFailed;
      setState(() => _checkError = message);
      if (err is! GitHubSyncException) {
        AppLog.instance.error("sync", "Check failed", err);
      }
    } finally {
      if (mounted && id == _checkId) setState(() => _checking = false);
    }
  }

  /// Runs one push or pull: saves the settings, looks at GitHub afresh, then
  /// hands over to [action].
  Future<void> _withGitHub(
    Strings s,
    Future<void> Function(GitHubSyncConfig config, SyncVersion? remote) action,
  ) async {
    if (_busy) return;
    final config = _currentConfig();
    if (!config.isValid) {
      setState(() => _error = s.githubErrConfig);
      return;
    }
    _checkId++;
    setState(() {
      _busy = true;
      _checking = false;
      _checkError = null;
      _error = null;
    });
    try {
      await _configStore.save(config);
      final remote = await _sync.fetch(config);
      if (!mounted) return;
      await _sync.accept(config, remote);
      if (!mounted) return;
      await action(config, remote);
    } on GitHubSyncException catch (e) {
      if (mounted) setState(() => _error = _errorMessage(s, e));
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pushGitHub(Strings s) => _withGitHub(s, (config, remote) async {
    if (remote != null) {
      switch (ref.read(syncStatusProvider)) {
        case SyncStatus.synced:
        case SyncStatus.ahead:
          break;
        case SyncStatus.behind:
        case SyncStatus.diverged:
        case SyncStatus.unlinked:
          final side = await _chooseSide(s, remote);
          if (side == null || !mounted) return;
          if (side == _Side.remote) return _takeRemote(s, config, remote);
      }
    }
    await _sendLocal(s, config, remote);
  });

  Future<void> _pullGitHub(Strings s) => _withGitHub(s, (config, remote) async {
    if (remote == null) {
      throw const GitHubSyncException(GitHubSyncErrorKind.notFound);
    }
    switch (ref.read(syncStatusProvider)) {
      case SyncStatus.synced:
        if (!_includeExtrasGitHub) {
          tell(context, s.syncStatusSynced);
          return;
        }
        if (!await _confirmReplace(s, s.githubPullLatest, remote.library)) {
          return;
        }
      case SyncStatus.behind:
        // Nothing here gets lost, except history and cache.
        if (_includeExtrasGitHub &&
            !await _confirmReplace(s, s.githubPullLatest, remote.library)) {
          return;
        }
      case SyncStatus.ahead:
      case SyncStatus.diverged:
      case SyncStatus.unlinked:
        final side = await _chooseSide(s, remote);
        if (side == null || !mounted) return;
        if (side == _Side.local) return _sendLocal(s, config, remote);
    }
    if (mounted) await _takeRemote(s, config, remote);
  });

  Future<void> _sendLocal(
    Strings s,
    GitHubSyncConfig config,
    SyncVersion? remote,
  ) async {
    final chinese = _chinese;
    final library = ref.read(libraryProvider);
    final contents = _describeBackup(
      library.dictionaries.length,
      library.presets.length,
      null,
      null,
    );
    final changes = [
      if (remote == null)
        "${s.syncFirstPush} $contents"
      else
        ..._changes(remote.library, library),
    ];
    if (changes.isEmpty) {
      if (!_includeExtrasGitHub) {
        tell(context, s.githubPushUpToDate);
        return;
      }
      changes.add(s.syncExtrasOnly);
    }
    final androidName = await AndroidBridge.instance.getDeviceName();
    final result = await _sync.push(
      config,
      library: library,
      includeExtras: _includeExtrasGitHub,
      message: syncCommitMessage(
        tag: buildSyncDeviceTag(
          hostOrModel: androidName.isNotEmpty ? androidName : null,
        ),
        changes: changes,
        chinese: chinese,
      ),
    );
    if (!mounted) return;
    if (result.unchanged) {
      tell(context, s.githubPushUpToDate);
      return;
    }
    if (_commits case final commits?) {
      final created = GitHubCommit(
        sha: result.sha,
        message: result.message.split("\n").first,
        date: DateTime.now().toUtc(),
      );
      setState(() => _commits = [created, ...commits].take(5).toList());
    }
    tell(context, s.githubPushDone(result.shortSha));
  }

  Future<void> _takeRemote(
    Strings s,
    GitHubSyncConfig config,
    SyncVersion remote,
  ) async {
    if (_includeExtrasGitHub) {
      final client = _client(config);
      final result = await client.pull(
        ref: remote.sha,
        includeHistoryAndCache: true,
      );
      await _replaceExtras(result);
    }
    await _sync.replaceLocal(remote.library, base: remote);
    if (mounted) tell(context, s.githubPullDone);
  }

  Future<void> _replaceExtras(GitHubPullResult result) async {
    if (result.history case final history?) {
      await ref.read(historyProvider.notifier).change((_) => history);
    }
    if (result.apiCache case final apiCache?) {
      await ref.read(apiCacheProvider.notifier).change((_) => apiCache);
    }
  }

  Future<void> _restoreCommit(Strings s, GitHubCommit commit) =>
      _withGitHub(s, (config, remote) async {
        final client = _client(config);
        final result = await client.pull(
          ref: commit.sha,
          includeHistoryAndCache: _includeExtrasGitHub,
        );
        if (!mounted ||
            !await _confirmReplace(s, commit.shortSha, result.library)) {
          return;
        }
        await _replaceExtras(result);
        // Going by the newest version makes the restored one count as a
        // change here, ready to be pushed.
        await _sync.replaceLocal(result.library, base: remote);
        if (mounted) tell(context, s.githubRestoredHint);
      });

  Future<void> _restoreBackup(Strings s, LibraryBackup backup) async {
    if (_busy) return;
    final label = _formatDate(backup.savedAt);
    if (!await _confirmReplace(s, label, backup.library, extras: false)) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _sync.replaceLocal(backup.library);
      if (mounted) tell(context, s.syncBackupRestored);
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<T?> _ask<T>(WidgetBuilder dialog) async {
    setState(() => _asking = true);
    try {
      return await showDialog<T>(context: context, builder: dialog);
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<bool> _confirmReplace(
    Strings s,
    String label,
    Library incoming, {
    bool extras = true,
  }) async {
    final changes = _changes(ref.read(libraryProvider), incoming);
    final confirmed = await _ask<bool>(
      (dialog) => AlertDialog(
        scrollable: true,
        title: Text(s.githubPullConfirmTitle(label)),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ChangeList(title: s.syncWillChange, changes: changes),
            const SizedBox(height: 12),
            Text(s.githubPullConfirmNote),
            if (extras && _includeExtrasGitHub) Text(s.syncExtrasOverwritten),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            key: const ValueKey("syncConfirmReplace"),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(s.syncReplace),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Asks which side to keep when going on would lose changes of the other.
  Future<_Side?> _chooseSide(Strings s, SyncVersion remote) {
    final status = ref.read(syncStatusProvider);
    final local = ref.read(libraryProvider);
    final base = ref.read(syncRecordProvider).base;
    return _ask<_Side>(
      (dialog) => AlertDialog(
        scrollable: true,
        title: Text(_statusText(s, status)),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (base == null)
              _ChangeList(
                title: s.syncDifference,
                changes: _changes(remote.library, local),
              )
            else ...[
              _ChangeList(
                title: s.syncLocalChanges,
                changes: _changes(base.library, local),
              ),
              _ChangeList(
                title: s.syncRemoteChanges(_origin(remote)),
                changes: _changes(base.library, remote.library),
              ),
            ],
            const SizedBox(height: 12),
            Text(s.syncChooseNote),
            if (_includeExtrasGitHub) Text(s.syncExtrasOverwritten),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(s.cancel),
          ),
          OutlinedButton(
            key: const ValueKey("syncUseRemote"),
            onPressed: () => Navigator.of(dialog).pop(_Side.remote),
            child: Text(s.syncUseRemote),
          ),
          OutlinedButton(
            key: const ValueKey("syncUseLocal"),
            onPressed: () => Navigator.of(dialog).pop(_Side.local),
            child: Text(s.syncUseLocal),
          ),
        ],
      ),
    );
  }

  /// When and where a version was pushed.
  String _origin(SyncVersion version) => [
    _formatDate(version.date),
    if (version.device.isNotEmpty) version.device,
  ].join(" · ");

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
      await _configStore.save(config);
      final commits = await _client(config).listCommits(limit: 5);
      if (mounted) setState(() => _commits = commits);
    } on GitHubSyncException catch (e) {
      if (mounted) setState(() => _error = _errorMessage(s, e));
    } catch (err) {
      _failed(err, s.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _statusPanel(Strings s, SyncStatus status) {
    final palette = Palette.of(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(color: palette.inkSoft);
    final base = ref.watch(syncRecordProvider.select((r) => r.base));
    final remote = ref.watch(remoteVersionProvider);
    final local = ref.watch(libraryProvider);
    final strong = switch (status) {
      SyncStatus.ahead || SyncStatus.behind || SyncStatus.diverged => true,
      SyncStatus.synced || SyncStatus.unlinked => false,
    };
    return Column(
      key: const ValueKey("syncStatusPanel"),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              _statusIcon(status),
              size: 20,
              color: strong ? palette.accent : palette.inkSoft,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _statusText(s, status),
                style: theme.textTheme.titleSmall,
              ),
            ),
            IconButton(
              key: const ValueKey("syncCheckBtn"),
              tooltip: s.syncCheckAgain,
              onPressed: _busy || _checking ? null : () => unawaited(_check()),
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ],
        ),
        if (_checking)
          Text(s.syncChecking, style: quiet)
        else if (_checkError case final error?)
          Text("$error ${s.syncLocalOnly}", style: quiet),
        if (base != null)
          Text(
            s.syncLocalVersion("${base.shortSha} · ${_origin(base)}"),
            style: quiet,
          ),
        if (status == SyncStatus.unlinked && remote != null) ...[
          Text(s.syncUnlinkedHint, style: quiet),
          _ChangeList(
            title: s.syncDifference,
            changes: _changes(remote.library, local),
            limit: 6,
          ),
        ],
        if (base != null &&
            (status == SyncStatus.ahead || status == SyncStatus.diverged))
          _ChangeList(
            title: s.syncLocalChanges,
            changes: _changes(base.library, local),
            limit: 6,
          ),
        if (base != null &&
            remote != null &&
            (status == SyncStatus.behind || status == SyncStatus.diverged))
          _ChangeList(
            title: s.syncRemoteChanges(_origin(remote)),
            changes: _changes(base.library, remote.library),
            limit: 6,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final status = ref.watch(syncStatusProvider);
    final backups = ref.watch(syncRecordProvider.select((r) => r.backups));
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
                  if (_busy && !_asking) const LinearProgressIndicator(),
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
                          _statusPanel(s, status),
                          const SizedBox(height: 8),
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
                              _SyncButton(
                                key: const ValueKey("githubPushBtn"),
                                emphasized: status == SyncStatus.ahead,
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_pushGitHub(s)),
                                icon: Icons.cloud_upload_outlined,
                                label: s.githubPush,
                              ),
                              _SyncButton(
                                key: const ValueKey("githubPullBtn"),
                                emphasized: status == SyncStatus.behind,
                                onPressed: _busy
                                    ? null
                                    : () => unawaited(_pullGitHub(s)),
                                icon: Icons.cloud_download_outlined,
                                label: s.githubPullLatest,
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
                                          maxLines: 2,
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
                                        : () => unawaited(_restoreCommit(s, c)),
                                    child: Text(s.githubRestore),
                                  ),
                                ),
                          ],
                          if (backups.isNotEmpty) ...[
                            const Divider(height: 24),
                            Text(
                              s.syncBackupsTitle,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: palette.inkSoft,
                              ),
                            ),
                            for (final backup in backups)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(_formatDate(backup.savedAt)),
                                subtitle: Text(
                                  _describeBackup(
                                    backup.library.dictionaries.length,
                                    backup.library.presets.length,
                                    null,
                                    null,
                                  ),
                                ),
                                trailing: TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => unawaited(
                                          _restoreBackup(s, backup),
                                        ),
                                  child: Text(s.syncBackupRestore),
                                ),
                              ),
                          ],
                          const Divider(height: 28),
                          TextField(
                            key: const ValueKey("githubRepoField"),
                            controller: _repo,
                            decoration: InputDecoration(
                              labelText: s.githubRepo,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            key: const ValueKey("githubTokenField"),
                            controller: _token,
                            obscureText: _obscureToken,
                            decoration: InputDecoration(
                              labelText: s.githubToken,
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

IconData _statusIcon(SyncStatus status) => switch (status) {
  SyncStatus.unlinked => Icons.help_outline,
  SyncStatus.synced => Icons.check_circle_outline,
  SyncStatus.ahead => Icons.arrow_upward,
  SyncStatus.behind => Icons.arrow_downward,
  SyncStatus.diverged => Icons.sync_problem_outlined,
};

String _statusText(Strings s, SyncStatus status) => switch (status) {
  SyncStatus.unlinked => s.syncStatusUnlinked,
  SyncStatus.synced => s.syncStatusSynced,
  SyncStatus.ahead => s.syncStatusAhead,
  SyncStatus.behind => s.syncStatusBehind,
  SyncStatus.diverged => s.syncStatusDiverged,
};

/// The status for the settings list, null while there is nothing to report.
String? syncStatusSummary(Strings s, SyncStatus status) =>
    status == SyncStatus.unlinked ? null : _statusText(s, status);

/// Filled when it is the step to take now, outlined otherwise.
class _SyncButton extends StatelessWidget {
  final bool emphasized;
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;

  const _SyncButton({
    super.key,
    required this.emphasized,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final image = Icon(icon, size: 18);
    return emphasized
        ? FilledButton.icon(
            onPressed: onPressed,
            icon: image,
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: image,
            label: Text(label),
          );
  }
}

class _ChangeList extends StatelessWidget {
  final String title;
  final List<String> changes;
  final int? limit;

  const _ChangeList({required this.title, required this.changes, this.limit});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final style = Theme.of(context).textTheme.bodyMedium;
    final shown = changes.take(limit ?? changes.length).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: style?.copyWith(fontWeight: FontWeight.w600)),
          if (changes.isEmpty) Text(s.syncNoChanges, style: style),
          for (final change in shown) Text("• $change", style: style),
          if (shown.length < changes.length)
            Text(
              s.syncMoreChanges(changes.length - shown.length),
              style: style,
            ),
        ],
      ),
    );
  }
}
