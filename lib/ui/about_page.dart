// The app's version, updating it, and the open source licences.

import "dart:async";

import "package:dictbund/api/app_update.dart";
import "package:dictbund/app_version.dart";
import "package:dictbund/state/update_state.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

/// The version and, once known, whether there is a newer one.
String versionSummary(Strings s, UpdateStatus status) {
  final version = "${s.version} $appVersion";
  final update = status.update;
  if (update != null) return "$version · ${s.updateNew(update.version)}";
  if (status.step == UpdateStep.current) return "$version · ${s.updateCurrent}";
  return version;
}

class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: palette.inkSoft,
      height: 1.6,
    );
    final status = ref.watch(updateProvider);
    final update = status.update;
    return Scaffold(
      appBar: AppBar(title: Text(s.about)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                const BookLogo(size: 220),
                const SizedBox(height: 16),
                Text("DictBund", style: theme.textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text(s.aboutTagline, style: quiet),
                const SizedBox(height: 16),
                const GoldRule(width: 140),
                const SizedBox(height: 16),
                Text("${s.version} $appVersion · MIT License", style: quiet),
                if (update != null) ...[
                  const SizedBox(height: 16),
                  _Changes(changes: update.changesSince(appVersion)),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: 240,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _UpdateButton(status: status),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        key: const ValueKey("openLicenses"),
                        onPressed: () => showLicensePage(
                          context: context,
                          applicationName: "DictBund",
                          applicationVersion: appVersion,
                          applicationLegalese:
                              "${s.aboutInspiration}\n${s.aboutCiyue}",
                        ),
                        child: Text(s.licenses),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Also tells how the last check or download went.
class _UpdateButton extends ConsumerWidget {
  final UpdateStatus status;
  const _UpdateButton({required this.status});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    const key = ValueKey("updateButton");
    final notifier = ref.read(updateProvider.notifier);
    if (status.update case final update?) {
      final size = (update.androidSize / (1024 * 1024)).toStringAsFixed(1);
      final label = switch (status.step) {
        UpdateStep.downloading => s.updateDownloading(status.progress),
        UpdateStep.downloadFailed => s.updateFailed,
        _ when ref.read(updateClientProvider).downloads => s.updateInstall(
          update.version,
          size,
        ),
        _ => s.updateOpenPage(update.version),
      };
      return FilledButton(
        key: key,
        onPressed: status.step == UpdateStep.downloading
            ? null
            : () => unawaited(notifier.install()),
        child: Text(label),
      );
    }
    return OutlinedButton(
      key: key,
      onPressed: status.step == UpdateStep.checking
          ? null
          : () => unawaited(notifier.check(asked: true)),
      child: Text(switch (status.step) {
        UpdateStep.checking => s.updateChecking,
        UpdateStep.current => s.updateCurrent,
        UpdateStep.checkFailed => s.updateCheckFailed,
        UpdateStep.nonePublished => s.updateNonePublished,
        _ => s.updateCheck,
      }),
    );
  }
}

class _Changes extends StatelessWidget {
  final List<VersionChanges> changes;
  const _Changes({required this.changes});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final style = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey("updateChanges"),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, change) in changes.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              Text(s.updateNew(change.version), style: style.titleSmall),
              const SizedBox(height: 4),
              Text(
                change.notes,
                style: style.bodyMedium?.copyWith(height: 1.6),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
