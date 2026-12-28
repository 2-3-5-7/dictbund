// Where the library stands against GitHub, and the steps that move either
// side. The sync page asks the questions; nothing here overwrites unasked.

import "package:dictbund/api/github_sync.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/library_diff.dart";
import "package:dictbund/data/sync_record.dart";
import "package:dictbund/state/providers.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

final syncRecordStoreProvider = Provider<SyncRecordStore>(
  (ref) => MemorySyncRecordStore(),
);
final initialSyncRecordProvider = Provider<SyncRecord>(
  (ref) => SyncRecord.empty,
);

class SyncRecordNotifier extends StoredNotifier<SyncRecord> {
  @override
  SyncRecordStore openStore() => ref.read(syncRecordStoreProvider);

  @override
  SyncRecord initial() => ref.read(initialSyncRecordProvider);
}

final syncRecordProvider = NotifierProvider<SyncRecordNotifier, SyncRecord>(
  SyncRecordNotifier.new,
);

final githubSyncClientProvider =
    Provider<GitHubSyncClient Function(GitHubSyncConfig config)>(
      (ref) => GitHubSyncClient.new,
    );

/// The newest version on GitHub as last seen, null until looked up.
class RemoteVersionNotifier extends Notifier<SyncVersion?> {
  @override
  SyncVersion? build() => null;

  void set(SyncVersion? version) => state = version;
}

final remoteVersionProvider =
    NotifierProvider<RemoteVersionNotifier, SyncVersion?>(
      RemoteVersionNotifier.new,
    );

enum SyncStatus {
  /// Never synced here, so there is no telling which side is newer.
  unlinked,
  synced,

  /// Only this device changed.
  ahead,

  /// Only GitHub changed.
  behind,

  /// Both changed.
  diverged,
}

SyncStatus syncStatusOf({
  required Library local,
  SyncVersion? base,
  SyncVersion? remote,
}) {
  if (remote != null && sameLibrary(remote.library, local)) {
    return SyncStatus.synced;
  }
  if (base == null) return SyncStatus.unlinked;
  final here = !sameLibrary(base.library, local);
  final there = remote != null && !sameLibrary(remote.library, base.library);
  return switch ((here, there)) {
    (false, false) => SyncStatus.synced,
    (true, false) => SyncStatus.ahead,
    (false, true) => SyncStatus.behind,
    (true, true) => SyncStatus.diverged,
  };
}

final syncStatusProvider = Provider<SyncStatus>(
  (ref) => syncStatusOf(
    local: ref.watch(libraryProvider),
    base: ref.watch(syncRecordProvider.select((r) => r.base)),
    remote: ref.watch(remoteVersionProvider),
  ),
);

final syncServiceProvider = Provider<SyncService>(SyncService.new);

class SyncService {
  final Ref _ref;

  SyncService(this._ref);

  GitHubSyncClient _client(GitHubSyncConfig config) =>
      _ref.read(githubSyncClientProvider)(config);

  SyncRecordNotifier get _record => _ref.read(syncRecordProvider.notifier);

  SyncVersion _version(
    GitHubSyncConfig config,
    GitHubCommit commit,
    Library library,
  ) => SyncVersion(
    repo: config.normalizedRepo,
    branch: config.normalizedBranch,
    sha: commit.sha,
    message: commit.message,
    date: commit.date,
    library: library,
  );

  /// The newest version on GitHub, or null if there is none yet. Only looks;
  /// [accept] is what makes the app go by it.
  Future<SyncVersion?> fetch(GitHubSyncConfig config) async {
    final client = _client(config);
    final commit = (await client.listCommits(limit: 1)).firstOrNull;
    if (commit == null) return null;
    // Most checks find nothing new, which needs no download.
    final base = _ref.read(syncRecordProvider).base;
    if (base != null &&
        base.sha == commit.sha &&
        base.isIn(config.normalizedRepo, config.normalizedBranch)) {
      return base;
    }
    try {
      final result = await client.pull(ref: commit.sha);
      return _version(config, commit, result.library);
    } on GitHubSyncException catch (e) {
      if (e.kind == GitHubSyncErrorKind.notFound) return null;
      rethrow;
    }
  }

  Future<void> accept(GitHubSyncConfig config, SyncVersion? remote) async {
    _ref.read(remoteVersionProvider.notifier).set(remote);
    final base = _ref.read(syncRecordProvider).base;
    if (remote != null &&
        sameLibrary(remote.library, _ref.read(libraryProvider))) {
      if (base?.sha != remote.sha) await _setBase(remote);
    } else if (base != null &&
        !base.isIn(config.normalizedRepo, config.normalizedBranch)) {
      // Another repository says nothing about this one.
      await _setBase(null);
    }
  }

  Future<GitHubPushResult> push(
    GitHubSyncConfig config, {
    required Library library,
    required String message,
    bool includeExtras = false,
  }) async {
    final result = await _client(config).push(
      library: library,
      history: includeExtras ? _ref.read(historyProvider) : null,
      apiCache: includeExtras ? _ref.read(apiCacheProvider) : null,
      message: message,
    );
    if (!result.unchanged) {
      final version = _version(
        config,
        GitHubCommit(
          sha: result.sha,
          message: result.message.split("\n").first,
          date: DateTime.now().toUtc(),
        ),
        library,
      );
      await _setBase(version);
      _ref.read(remoteVersionProvider.notifier).set(version);
    }
    return result;
  }

  /// Puts [library] in place of the local one, which is kept as a backup if
  /// it differs. [base] is the version on GitHub this device then goes by.
  Future<void> replaceLocal(Library library, {SyncVersion? base}) async {
    final current = _ref.read(libraryProvider);
    if (!sameLibrary(current, library)) {
      final backup = LibraryBackup(savedAt: DateTime.now(), library: current);
      await _record.change((r) => r.withBackup(backup));
      await _ref.read(libraryProvider.notifier).change((_) => library);
    }
    if (base != null) await _setBase(base);
  }

  Future<void> _setBase(SyncVersion? base) =>
      _record.change((r) => r.withBase(base));
}
