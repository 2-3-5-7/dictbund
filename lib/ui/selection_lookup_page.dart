// Looking up text from other apps on Android: the book button beside a
// selection, the lookup of copied text, and the apps in which they work.

import "dart:async";
import "dart:typed_data";

import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:material_ui/material_ui.dart";

class SelectionLookupPage extends StatefulWidget {
  const SelectionLookupPage({super.key});

  @override
  State<SelectionLookupPage> createState() => _SelectionLookupPageState();
}

class _SelectionLookupPageState extends State<SelectionLookupPage> {
  final _bridge = AndroidBridge.instance;
  final _filter = TextEditingController();
  final _icons = <String, Future<Uint8List?>>{};
  late final AppLifecycleListener _lifecycle;
  bool _on = false;
  CopyLookup _copy = (allowed: false, on: false);

  /// Null while loading. The chosen ones come first; ticking one does not
  /// move it, so that the list stays still under the finger.
  List<SelectionApp>? _apps;

  @override
  void initState() {
    super.initState();
    unawaited(_loadState());
    unawaited(_loadApps());
    // The service is switched on in the system settings.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_loadState()));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _filter.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final on = await _bridge.isSelectionLookupOn();
    final copy = await _bridge.copyLookup();
    if (!mounted) return;
    setState(() {
      _on = on;
      _copy = copy;
    });
  }

  Future<void> _setCopy(bool on) async {
    if (on && !_copy.allowed) {
      final s = Strings.of(context);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.selectionLookupCopy),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.selectionLookupCopyGrant),
              const SizedBox(height: 12),
              const SelectableText(
                "adb shell pm grant org.dictbund.dictbund "
                "android.permission.READ_LOGS",
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      );
      return;
    }
    await _bridge.setCopyLookup(on);
    await _loadState();
  }

  Future<void> _loadApps() async {
    final apps = await _bridge.selectionApps();
    apps.sort((a, b) {
      if (a.on != b.on) return a.on ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    if (mounted) setState(() => _apps = apps);
  }

  void _choose(SelectionApp app, bool on) {
    unawaited(_bridge.setSelectionApp(app.package, on));
    setState(() {
      _apps = [
        for (final a in _apps!)
          a.package == app.package
              ? (package: a.package, name: a.name, on: on)
              : a,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final quiet = TextStyle(fontSize: 13, height: 1.6, color: palette.inkSoft);
    final copyOn = _copy.on && _copy.allowed;
    final query = _filter.text.trim().toLowerCase();
    final apps = _apps
        ?.where(
          (a) =>
              a.name.toLowerCase().contains(query) ||
              a.package.toLowerCase().contains(query),
        )
        .toList();
    Widget centred(Widget child) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: child,
      ),
    );
    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                key: const ValueKey("selectionLookupService"),
                leading: const Icon(Icons.accessibility_new),
                title: Text(s.selectionLookupService),
                subtitle: Text(
                  _on ? s.selectionLookupOn : s.selectionLookupOff,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(_bridge.openAccessibilitySettings()),
              ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                key: const ValueKey("selectionLookupAppInfo"),
                leading: const Icon(Icons.info_outline),
                title: Text(s.selectionLookupAppInfo),
                subtitle: Text(s.selectionLookupAppInfoHelp),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(_bridge.openAppInfo()),
              ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                key: const ValueKey("selectionLookupCopy"),
                leading: const Icon(Icons.content_copy),
                title: Text(s.selectionLookupCopy),
                subtitle: Text(s.selectionLookupCopyHelp),
                trailing: AppSwitch(
                  value: copyOn,
                  onChanged: (on) => unawaited(_setCopy(on)),
                ),
                onTap: () => unawaited(_setCopy(!copyOn)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 20),
          child: Text(
            _on ? s.selectionLookupOnHelp : s.selectionLookupHelp,
            style: quiet,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            s.selectionLookupApps,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey("selectionAppFilter"),
          controller: _filter,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: s.selectionLookupAppSearch,
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 19),
            suffixIcon: _filter.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(_filter.clear),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        if (apps == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.selectionLookupTitle)),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: 1 + (apps?.length ?? 0),
        itemBuilder: (context, index) {
          if (index == 0) return centred(top);
          final app = apps![index - 1];
          return centred(
            ListTile(
              key: ValueKey("selectionApp:${app.package}"),
              leading: SizedBox.square(
                dimension: 36,
                child: FutureBuilder(
                  future: _icons[app.package] ??= _bridge.appIcon(app.package),
                  builder: (_, icon) => icon.data == null
                      ? const Icon(Icons.android)
                      : Image.memory(icon.data!, gaplessPlayback: true),
                ),
              ),
              title: Text(app.name),
              trailing: AppSwitch(
                value: app.on,
                onChanged: (on) => _choose(app, on),
              ),
              onTap: () => _choose(app, !app.on),
            ),
          );
        },
      ),
    );
  }
}
