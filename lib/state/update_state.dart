// Whether there is a newer version of the app, and getting it.

import "package:dictbund/api/app_update.dart";
import "package:dictbund/app_version.dart";
import "package:dictbund/data/app_log.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

final updateClientProvider = Provider<UpdateClient>(
  (ref) => GitHubUpdateClient(),
);

enum UpdateStep {
  unknown,
  checking,
  current,
  available,
  downloading,
  checkFailed,
  nonePublished,
  downloadFailed,
}

class UpdateStatus {
  final UpdateStep step;

  /// Set from [UpdateStep.available] on.
  final AppUpdate? update;

  /// Percent of the download.
  final int progress;

  const UpdateStatus(this.step, {this.update, this.progress = 0});
}

class UpdateNotifier extends Notifier<UpdateStatus> {
  static const _checkAgainAfter = Duration(hours: 1);
  DateTime? _checked;

  @override
  UpdateStatus build() => const UpdateStatus(UpdateStep.unknown);

  /// Looks for a newer version. When not [asked] for by the user it does so
  /// at most once an hour and says nothing about a failure.
  Future<void> check({bool asked = false}) async {
    final before = state;
    if (before.step == UpdateStep.checking ||
        before.step == UpdateStep.downloading) {
      return;
    }
    final checked = _checked;
    if (!asked &&
        checked != null &&
        DateTime.now().difference(checked) < _checkAgainAfter) {
      return;
    }
    state = UpdateStatus(UpdateStep.checking, update: before.update);
    try {
      final update = await ref.read(updateClientProvider).latest();
      _checked = DateTime.now();
      state = isNewerVersion(update.version, appVersion)
          ? UpdateStatus(UpdateStep.available, update: update)
          : const UpdateStatus(UpdateStep.current);
    } catch (e) {
      AppLog.instance.warn("update", "check failed: $e");
      final failure = e is NoUpdatePublished
          ? UpdateStep.nonePublished
          : UpdateStep.checkFailed;
      state = asked ? UpdateStatus(failure) : before;
    }
  }

  Future<void> install() async {
    final update = state.update;
    if (update == null || state.step == UpdateStep.downloading) return;
    final client = ref.read(updateClientProvider);
    if (client.downloads) {
      state = UpdateStatus(UpdateStep.downloading, update: update);
    }
    try {
      await client.install(update, (share) {
        final percent = (share * 100).floor().clamp(0, 100);
        if (percent == state.progress) return;
        state = UpdateStatus(
          UpdateStep.downloading,
          update: update,
          progress: percent,
        );
      });
      state = UpdateStatus(UpdateStep.available, update: update);
    } catch (e) {
      AppLog.instance.warn("update", "install failed: $e");
      state = UpdateStatus(UpdateStep.downloadFailed, update: update);
    }
  }
}

final updateProvider = NotifierProvider<UpdateNotifier, UpdateStatus>(
  UpdateNotifier.new,
);
