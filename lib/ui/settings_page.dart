import "dart:async";
import "dart:io";

import "package:dictbund/data/settings.dart";
import "package:dictbund/mdx/mdx_cache.dart";
import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/state/sync_state.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/history_page.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:dictbund/web/preload_window.dart";
import "package:dictbund/web/web_page.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

const appVersion = "0.10.0";

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  MdxCacheStats _mdxCache = const MdxCacheStats(count: 0, bytes: 0);
  bool _selectionLookupOn = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMdxCacheStats());
    unawaited(_loadSelectionLookup());
    // It is switched on in the system settings, so look again on return.
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_loadSelectionLookup()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _loadSelectionLookup() async {
    final on = await AndroidBridge.instance.isSelectionLookupOn();
    if (mounted && on != _selectionLookupOn) {
      setState(() => _selectionLookupOn = on);
    }
  }

  Future<void> _setUpSelectionLookup(BuildContext context) async {
    final bridge = AndroidBridge.instance;
    final on = _selectionLookupOn;
    final s = Strings.of(context);
    final open = await showDialog<Future<void> Function()>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.selectionLookupTitle),
        content: SingleChildScrollView(
          child: Text(on ? s.selectionLookupOnHelp : s.selectionLookupHelp),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(bridge.openAppInfo),
            child: Text(s.selectionLookupAppInfo),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialog).pop(bridge.openAccessibilitySettings),
            child: Text(on ? s.selectionLookupSwitch : s.selectionLookupOpen),
          ),
        ],
      ),
    );
    await open?.call();
  }

  Future<void> _loadMdxCacheStats() async {
    try {
      final stats = await MdxIndexCache.shared.stats();
      if (mounted) setState(() => _mdxCache = stats);
    } catch (_) {
      // Ignore in widget tests where path_provider has no channel.
    }
  }

  Future<void> _confirmClearMdxCache(BuildContext context) async {
    final s = Strings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.mdxCacheClearQuestion),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await MdxIndexCache.shared.clear();
    await _loadMdxCacheStats();
    if (context.mounted) tell(context, s.mdxCacheCleared);
  }

  String _limitLabel(Strings s, int value) =>
      value == 0 ? s.webPreloadAll : s.webPreloadCount(value);

  String _formatBytes(int bytes) {
    if (bytes < 1024) return "$bytes B";
    if (bytes < 1024 * 1024) return "${(bytes / 1024).toStringAsFixed(1)} KB";
    return "${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB";
  }

  Future<void> _confirmClearApiCache(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final s = Strings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.apiCacheClearQuestion),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(apiCacheProvider.notifier).change((c) => c.clear());
    if (context.mounted) tell(context, s.apiCacheCleared);
  }

  Future<void> _pickWebPreloadLimit(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final s = Strings.of(context);
    final chosen = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(s.webPreloadTitle),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              s.webPreloadHelp,
              style: Theme.of(dialog).textTheme.bodySmall,
            ),
          ),
          for (final choice in webPreloadLimitChoices)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialog).pop(choice),
              child: Row(
                children: [
                  Icon(
                    choice == current
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                    color: choice == current
                        ? Palette.of(dialog).ink
                        : Palette.of(dialog).inkSoft,
                  ),
                  const SizedBox(width: 12),
                  Text(_limitLabel(s, choice)),
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen == null || chosen == current) return;
    await ref
        .read(settingsProvider.notifier)
        .change((settings) => settings.withWebPreloadLimit(chosen));
  }

  Future<void> _updateDesktopShortcuts(
    BuildContext context,
    WidgetRef ref,
    AppSettings Function(AppSettings current) update,
  ) async {
    final s = Strings.of(context);
    await ref.read(settingsProvider.notifier).change(update);
    final latest = ref.read(settingsProvider);
    final ok = await DesktopHotkeys.instance.apply(latest);
    if (!ok && context.mounted) {
      tell(context, s.summonHotkeyConflict);
    }
  }

  Future<void> _editSummonHotkey(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    unawaited(DesktopHotkeys.instance.pause());
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _HotkeyRecorderDialog(initial: current),
    );
    if (!context.mounted) return;
    if (picked == null) {
      await DesktopHotkeys.instance.apply(ref.read(settingsProvider));
      return;
    }
    await _updateDesktopShortcuts(
      context,
      ref,
      (st) => st.withSummonHotkey(picked),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final syncStatus = ref.watch(syncStatusProvider);
    final theme = Theme.of(context);
    final isMobile = switch (theme.platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    final missingFonts = ref.watch(missingFontsProvider).value ?? const [];
    final isWindowsUi = theme.platform == TargetPlatform.windows;
    final isAndroidUi = theme.platform == TargetPlatform.android;
    final settings = ref.watch(settingsProvider);
    final limit = settings.effectiveWebPreloadLimit(mobile: isMobile);
    final historyCount = ref.watch(historyProvider.select((h) => h.length));
    final apiCache = ref.watch(apiCacheProvider);
    final webRemoteDebug = settings.webRemoteDebug;
    final isAndroidDebug = !kIsWeb && Platform.isAndroid && isAndroidUi;
    final showRemoteDebug =
        (!kIsWeb && Platform.isWindows && isWindowsUi) || isAndroidDebug;
    final activeDebugPort = windowsRemoteDebugPort;
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: SectionHeader(title: text),
    );
    return Scaffold(
      appBar: wide ? null : AppBar(title: Text(s.settings)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          wide ? 24 : 16,
          wide ? 18 : 4,
          wide ? 24 : 16,
          28,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          key: const ValueKey("settingsSyncTile"),
                          leading: const Icon(Icons.sync_outlined),
                          title: Text(s.syncTitle),
                          subtitle: Text(
                            syncStatusSummary(s, syncStatus) ?? s.syncSubtitle,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => unawaited(openSyncPage(context)),
                        ),
                        const Divider(indent: 16, endIndent: 16),
                        ListTile(
                          key: const ValueKey("webPreloadLimitTile"),
                          leading: const Icon(Icons.bolt_outlined),
                          title: Text(s.webPreloadTitle),
                          subtitle: Text(_limitLabel(s, limit)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => unawaited(
                            _pickWebPreloadLimit(context, ref, limit),
                          ),
                        ),
                        const Divider(indent: 16, endIndent: 16),
                        ListTile(
                          key: const ValueKey("settingsHistoryTile"),
                          leading: const Icon(Icons.history),
                          title: Text(s.history),
                          subtitle: Text(s.historyCount(historyCount)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => unawaited(
                            openHistoryPage(context, pickWord: false),
                          ),
                        ),
                        const Divider(indent: 16, endIndent: 16),
                        ListTile(
                          key: const ValueKey("settingsApiCacheTile"),
                          leading: const Icon(Icons.cached_outlined),
                          title: Text(s.apiCacheTitle),
                          subtitle: Text(
                            s.apiCacheSummary(
                              apiCache.length,
                              _formatBytes(apiCache.totalBytes),
                            ),
                          ),
                          trailing: apiCache.isEmpty
                              ? null
                              : TextButton(
                                  key: const ValueKey("clearApiCache"),
                                  onPressed: () => unawaited(
                                    _confirmClearApiCache(context, ref),
                                  ),
                                  child: Text(s.apiCacheClear),
                                ),
                        ),
                        const Divider(indent: 16, endIndent: 16),
                        ListTile(
                          key: const ValueKey("settingsMdxCacheTile"),
                          leading: const Icon(Icons.storage_outlined),
                          title: Text(s.mdxCacheTitle),
                          subtitle: Text(
                            s.mdxCacheSummary(
                              _mdxCache.count,
                              _formatBytes(_mdxCache.bytes),
                            ),
                          ),
                          trailing: _mdxCache.count == 0
                              ? null
                              : TextButton(
                                  key: const ValueKey("clearMdxCache"),
                                  onPressed: () =>
                                      unawaited(_confirmClearMdxCache(context)),
                                  child: Text(s.mdxCacheClear),
                                ),
                        ),
                        if (showRemoteDebug) ...[
                          const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            key: const ValueKey("webRemoteDebugTile"),
                            leading: const Icon(Icons.bug_report_outlined),
                            title: Text(s.webRemoteDebugTitle),
                            subtitle: Text(
                              isAndroidDebug
                                  ? (webRemoteDebug
                                        ? s.webRemoteDebugAndroidActive
                                        : s.webRemoteDebugAndroidOff)
                                  : (webRemoteDebug
                                        ? (activeDebugPort != null
                                              ? s.webRemoteDebugActive(
                                                  activeDebugPort,
                                                )
                                              : s.webRemoteDebugRestart)
                                        : (activeDebugPort != null
                                              ? s.webRemoteDebugRestart
                                              : s.webRemoteDebugOff)),
                            ),
                            trailing: AppSwitch(
                              value: webRemoteDebug,
                              onChanged: (value) {
                                unawaited(
                                  ref
                                      .read(settingsProvider.notifier)
                                      .change(
                                        (st) => st.withWebRemoteDebug(value),
                                      ),
                                );
                                if (isAndroidDebug) {
                                  unawaited(configureAndroidRemoteDebug(value));
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isAndroidUi) ...[
                    heading(s.quickLookupSection),
                    Card(
                      child: ListTile(
                        key: const ValueKey("selectionLookupTile"),
                        leading: const Icon(Icons.touch_app_outlined),
                        title: Text(s.selectionLookupTitle),
                        subtitle: Text(
                          _selectionLookupOn
                              ? s.selectionLookupOn
                              : s.selectionLookupOff,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => unawaited(_setUpSelectionLookup(context)),
                      ),
                    ),
                  ],
                  if (isWindowsUi) ...[
                    heading(s.shortcutsSection),
                    Card(
                      key: const ValueKey("desktopShortcutsCard"),
                      child: Column(
                        children: [
                          ListTile(
                            key: const ValueKey("settingsSummonHotkeyTile"),
                            leading: const Icon(Icons.keyboard_outlined),
                            title: Text(s.summonHotkeyTitle),
                            subtitle: Text(
                              settings.summonHotkey.isEmpty
                                  ? s.summonHotkeyUnset
                                  : settings.summonHotkey,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => unawaited(
                              _editSummonHotkey(
                                context,
                                ref,
                                settings.summonHotkey,
                              ),
                            ),
                          ),
                          const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            key: const ValueKey("settingsDoubleCtrlCTile"),
                            leading: const Icon(Icons.content_copy_outlined),
                            title: Text(s.doubleCtrlCTitle),
                            subtitle: Text(s.doubleCtrlCHelp),
                            trailing: AppSwitch(
                              value: settings.doubleCtrlCLookup,
                              onChanged: (value) => unawaited(
                                _updateDesktopShortcuts(
                                  context,
                                  ref,
                                  (st) => st.withDoubleCtrlCLookup(value),
                                ),
                              ),
                            ),
                          ),
                          const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            key: const ValueKey("settingsAltDblClickTile"),
                            leading: const Icon(Icons.ads_click_outlined),
                            title: Text(s.altDoubleClickTitle),
                            subtitle: Text(s.altDoubleClickHelp),
                            trailing: AppSwitch(
                              value: settings.altDoubleClickLookup,
                              onChanged: (value) => unawaited(
                                _updateDesktopShortcuts(
                                  context,
                                  ref,
                                  (st) => st.withAltDoubleClickLookup(value),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (missingFonts.isNotEmpty) ...[
                    heading(s.missingFontsTitle),
                    Card(
                      child: ListTile(
                        key: const ValueKey("missingFonts"),
                        leading: const Icon(Icons.font_download_outlined),
                        title: Text(missingFonts.map(s.missingFont).join("\n")),
                      ),
                    ),
                  ],
                  heading(s.about),
                  Card(
                    child: ListTile(
                      key: const ValueKey("openAbout"),
                      leading: const Ornament(size: 28),
                      title: const Text("DictBund"),
                      subtitle: Text("${s.version} $appVersion"),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => unawaited(
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AboutPage(),
                          ),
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
    );
  }
}

class _HotkeyRecorderDialog extends StatefulWidget {
  final String initial;
  const _HotkeyRecorderDialog({required this.initial});

  @override
  State<_HotkeyRecorderDialog> createState() => _HotkeyRecorderDialogState();
}

class _HotkeyRecorderDialogState extends State<_HotkeyRecorderDialog> {
  late String _recorded = widget.initial;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    super.dispose();
  }

  bool _onHardwareKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return true;
    }
    final hw = HardwareKeyboard.instance;
    final formatted = formatDesktopHotkeyFromEvent(
      logicalKey: event.logicalKey,
      ctrl: hw.isControlPressed,
      alt: hw.isAltPressed,
      shift: hw.isShiftPressed,
      win: hw.isMetaPressed,
    );
    if (formatted != null) {
      setState(() => _recorded = formatted);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    return AlertDialog(
      title: Text(s.summonHotkeyTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.summonHotkeyDialogHelp,
            style: TextStyle(fontSize: 12, color: palette.inkSoft),
          ),
          const SizedBox(height: 16),
          Container(
            key: const ValueKey("hotkeyRecorderPreview"),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.raised,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.line),
            ),
            child: Text(
              _recorded.isEmpty ? s.summonHotkeyUnset : _recorded,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _recorded.isEmpty ? palette.inkSoft : palette.ink,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                key: const ValueKey("hotkeyClearBtn"),
                onPressed: () => setState(() => _recorded = ""),
                child: Text(s.summonHotkeyClear),
              ),
              TextButton(
                key: const ValueKey("hotkeyResetBtn"),
                onPressed: () =>
                    setState(() => _recorded = defaultSummonHotkey),
                child: Text(s.summonHotkeyReset),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey("hotkeySaveBtn"),
          onPressed: () => Navigator.of(context).pop(_recorded),
          child: Text(s.save),
        ),
      ],
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: palette.inkSoft,
      height: 1.6,
    );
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
                Text("${s.version} $appVersion", style: quiet),
                const SizedBox(height: 4),
                Text(s.aboutInspiration, style: quiet),
                const SizedBox(height: 4),
                Text(s.aboutCiyue, style: quiet, textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text("MIT License", style: quiet),
                const SizedBox(height: 20),
                OutlinedButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: "DictBund",
                    applicationVersion: appVersion,
                  ),
                  child: Text(s.licenses),
                ),
                const SizedBox(height: 24),
                const Ornament(size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
