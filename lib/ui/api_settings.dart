// The AI services: a list to add to, and a page for each. The list itself
// belongs to the library; addresses and keys stay in this device's secure
// storage.

import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

String aiTypeLabel(Strings s, AiService type) => switch (type) {
  AiService.openrouter => "OpenRouter",
  AiService.deepseek => "DeepSeek",
  AiService.custom => s.serviceCustom,
};

String aiConnectionLabel(Strings s, AiConnection service) =>
    service.name.isEmpty ? aiTypeLabel(s, service.type) : service.name;

/// The name of the service a dictionary uses.
String aiProviderLabel(Strings s, List<AiConnection> services, String id) {
  if (id.trim().isEmpty) return "";
  final service = AiConnection.find(services, id);
  return service == null ? s.serviceMissing : aiConnectionLabel(s, service);
}

/// Opens the page of the service [id], or the list when there is none.
Future<void> openApiSettings(BuildContext context, [String id = ""]) {
  final container = ProviderScope.containerOf(context, listen: false);
  final service = container.read(libraryProvider).service(id);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          service == null ? const ApiSettings() : _ServicePage(service),
    ),
  );
}

class ApiSettings extends ConsumerWidget {
  const ApiSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final services = ref.watch(libraryProvider.select((l) => l.services));
    return Scaffold(
      appBar: AppBar(title: Text(s.apiSettings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (services.isNotEmpty)
                    Card(
                      child: Column(
                        children: [
                          for (final (i, service) in services.indexed) ...[
                            if (i > 0) const Divider(indent: 16, endIndent: 16),
                            _ServiceTile(service, key: ValueKey(service.id)),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey("apiServiceAdd"),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(s.serviceAdd),
                      onPressed: () => unawaited(
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const _ServicePage(null),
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

class _ServiceTile extends ConsumerWidget {
  const _ServiceTile(this.service, {super.key});
  final AiConnection service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final stored = ref.watch(aiProfileProvider(service.id));
    final profile = stored.value;
    final ready = profile != null && profile.usableFor(service.type);
    final detail = stored.isLoading
        ? ""
        : ready
        ? Uri.parse(profile.endpoint).host
        : s.serviceNotSet;
    return ListTile(
      title: Text(
        aiConnectionLabel(s, service),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          if (service.name.isNotEmpty) aiTypeLabel(s, service.type),
          detail,
        ].join(" · "),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(openApiSettings(context, service.id)),
    );
  }
}

/// One service. Null [initial] starts a new one, which joins the list once
/// it has a name or a usable address.
class _ServicePage extends ConsumerStatefulWidget {
  const _ServicePage(this.initial);
  final AiConnection? initial;

  @override
  ConsumerState<_ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends ConsumerState<_ServicePage> {
  late final AiProfiles _profiles;
  late final LibraryNotifier _library;
  late final ProviderContainer _container;
  late Strings _strings;

  late final String _id = widget.initial?.id ?? newId();
  late AiService type = widget.initial?.type ?? AiService.custom;
  late bool _listed = widget.initial != null;
  late final name = TextEditingController(text: widget.initial?.name);
  final url = TextEditingController(), token = TextEditingController();
  late String _lastName;

  bool busy = true;
  bool _hydrating = true;

  /// The name or the kind is not in the library yet.
  bool _infoDirty = false;

  /// The address or the key is not in secure storage yet.
  bool _dirty = false;
  bool _testing = false;
  Timer? _saveTimer;
  AiRequest? _activeTest;
  String? error;
  String? savedUrl;
  ({bool ok, String text})? _testResult;

  @override
  void initState() {
    super.initState();
    _profiles = ref.read(aiProfilesProvider);
    _library = ref.read(libraryProvider.notifier);
    _container = ProviderScope.containerOf(context, listen: false);
    _lastName = name.text.trim();
    name.addListener(_onNameChanged);
    for (final c in [url, token]) {
      c.addListener(_onFieldChanged);
    }
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strings = Strings.of(context);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _activeTest?.close();
    if (!busy) _flushOnDispose();
    for (final c in [name, url, token]) {
      c.dispose();
    }
    super.dispose();
  }

  AiProfile _currentProfile() => AiProfile(url.text.trim(), token.text.trim());

  void _onNameChanged() {
    if (_hydrating || name.text.trim() == _lastName) return;
    _lastName = name.text.trim();
    _infoDirty = true;
    _scheduleSave();
  }

  void _onFieldChanged() {
    if (_hydrating) return;
    _dirty = true;
    if (_testResult != null || error != null) {
      setState(() {
        _testResult = null;
        error = null;
      });
    }
    _scheduleSave();
  }

  void _changeType(AiService next) {
    final suggested = url.text.trim().isEmpty || url.text == type.endpoint;
    setState(() {
      type = next;
      _testResult = null;
    });
    _infoDirty = true;
    if (suggested && url.text != next.endpoint) {
      url.text = next.endpoint;
      _onUrlEdited(next.endpoint);
    }
    _scheduleSave();
  }

  /// A key belongs to its address, so another address needs it again.
  void _onUrlEdited(String value) {
    if (savedUrl != null && value.trim() != savedUrl) {
      token.clear();
      savedUrl = null;
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_persistCurrent());
    });
  }

  Future<void> _load() async {
    try {
      final data = _listed ? await _profiles.read(_id) : null;
      if (!mounted) return;
      savedUrl = data?.endpoint;
      url.text = savedUrl ?? type.endpoint;
      token.text = data?.key ?? "";
    } catch (_) {
      // Show the form with the message, so the key can be entered again.
      if (!mounted) return;
      url.text = type.endpoint;
      error = _strings.apiStorage;
    }
    _hydrating = false;
    setState(() => busy = false);
  }

  /// What to put in the library now, or null when nothing is new.
  AiConnection? _takeInfo() {
    final typed = name.text.trim();
    if (_listed && !_infoDirty) return null;
    if (!_listed && typed.isEmpty && !_currentProfile().usableFor(type)) {
      return null;
    }
    final chosen = _listed || typed.isNotEmpty ? typed : _freeName();
    _infoDirty = false;
    _listed = true;
    return AiConnection(id: _id, name: chosen, type: type);
  }

  /// Empty, or a numbered name when another service already shows the name
  /// of this kind.
  String _freeName() {
    final label = aiTypeLabel(_strings, type);
    final taken = {
      for (final service in _container.read(libraryProvider).services)
        aiConnectionLabel(_strings, service),
    };
    if (!taken.contains(label)) return "";
    var number = 2;
    while (taken.contains("$label $number")) {
      number++;
    }
    return "$label $number";
  }

  Future<bool> _persistCurrent() async {
    if (busy) return true;
    if (_takeInfo() case final info?) {
      unawaited(_library.change((l) => l.putService(info)));
      if (name.text.trim() != info.name) {
        _lastName = info.name;
        name.text = info.name;
      }
      setState(() {});
    }
    if (!_dirty) return true;
    final profile = _currentProfile();
    if (!profile.usableFor(type)) return false;
    _dirty = false;
    try {
      await _profiles.save(_id, profile);
      _container.invalidate(aiProfileProvider(_id));
      if (mounted) setState(() => savedUrl = profile.endpoint);
      return true;
    } catch (_) {
      if (mounted) setState(() => error = _strings.apiStorage);
      return false;
    }
  }

  void _flushOnDispose() {
    final info = _takeInfo();
    final profile = _currentProfile();
    final saveProfile = _dirty && profile.usableFor(type);
    if (info == null && !saveProfile) return;
    // Providers must not change while the page is being taken down.
    unawaited(
      Future(() async {
        if (info != null) await _library.change((l) => l.putService(info));
        if (!saveProfile) return;
        await _profiles.save(_id, profile);
        _container.invalidate(aiProfileProvider(_id));
      }),
    );
  }

  Future<void> _delete() async {
    final s = _strings;
    final users = _container.read(libraryProvider).dictionariesUsing(_id);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.apiReset),
        content: users.isEmpty
            ? null
            : Text(s.serviceInUse([for (final d in users) d.fullName])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            key: const ValueKey("apiDeleteConfirm"),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    _saveTimer?.cancel();
    _activeTest?.close();
    // Nothing on this page may be saved again from here on.
    setState(() => busy = true);
    try {
      await _profiles.save(_id, null);
      await _library.change((l) => l.removeService(_id));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = s.apiStorage;
        });
      }
    }
  }

  Future<void> _testConnection() async {
    if (_testing || busy) return;
    final s = Strings.of(context);
    final target = type;
    final profile = _currentProfile();
    if (!profile.usableFor(target)) {
      setState(() => _testResult = (ok: false, text: s.apiCheck));
      return;
    }
    _saveTimer?.cancel();
    _dirty = true;
    await _persistCurrent();
    if (!mounted) return;
    final req = AiRequest(_profiles);
    _activeTest = req;
    final sw = Stopwatch()..start();
    setState(() {
      _testing = true;
      _testResult = null;
      error = null;
    });
    try {
      final models = await req.fetchModels(target, profile, verifyAuth: true);
      if (!mounted || _activeTest != req) return;
      setState(() {
        _testResult = (
          ok: true,
          text: s.apiModelsOk(sw.elapsedMilliseconds, models.length),
        );
      });
    } on ApiStatus catch (e) {
      if (!mounted || _activeTest != req) return;
      setState(() {
        _testResult = (ok: false, text: s.apiTestFailed(e.summary));
      });
    } on AiFailure catch (f) {
      if (!mounted || _activeTest != req) return;
      final msg = switch (f) {
        AiFailure.network => s.apiNetwork,
        AiFailure.response => s.apiResponse,
        AiFailure.setup => s.apiCheck,
      };
      setState(() => _testResult = (ok: false, text: s.apiTestFailed(msg)));
    } catch (_) {
      if (!mounted || _activeTest != req) return;
      setState(
        () => _testResult = (ok: false, text: s.apiTestFailed(s.apiNetwork)),
      );
    } finally {
      if (_activeTest == req) _activeTest = null;
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_listed ? s.service : s.serviceAdd),
        actions: [
          if (!busy && _listed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                key: const ValueKey("apiDelete"),
                onPressed: _testing ? null : () => unawaited(_delete()),
                child: Text(s.delete),
              ),
            ),
        ],
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const ValueKey("apiNameField"),
                          controller: name,
                          decoration: InputDecoration(
                            labelText: s.serviceName,
                            hintText: aiTypeLabel(s, type),
                          ),
                        ),
                        const SizedBox(height: 20),
                        DropdownButtonFormField<AiService>(
                          key: const ValueKey("apiTypeField"),
                          initialValue: type,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: s.serviceType),
                          items: [
                            for (final v in AiService.values)
                              DropdownMenuItem(
                                value: v,
                                child: Text(aiTypeLabel(s, v)),
                              ),
                          ],
                          onChanged: _testing
                              ? null
                              : (v) {
                                  if (v != null && v != type) _changeType(v);
                                },
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          key: const ValueKey("apiUrlField"),
                          controller: url,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: s.apiUrl,
                            helperText: s.endpointHelp,
                            helperMaxLines: 3,
                          ),
                          onChanged: _onUrlEdited,
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          key: const ValueKey("apiKeyField"),
                          controller: token,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            labelText: s.apiKey,
                            helperText: s.keyHint,
                            helperMaxLines: 3,
                          ),
                        ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              error!,
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                        OutlinedButton(
                          key: const ValueKey("apiTestBtn"),
                          onPressed: _testing
                              ? null
                              : () => unawaited(_testConnection()),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_testing) ...[
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Text(_testing ? s.apiTesting : s.apiTest),
                            ],
                          ),
                        ),
                        if (_testResult case final res?)
                          Padding(
                            key: const ValueKey("apiTestResult"),
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    res.ok
                                        ? Icons.check_circle_outline
                                        : Icons.error_outline,
                                    size: 14,
                                    color: res.ok
                                        ? const Color(0xFF5A7A58)
                                        : Theme.of(context).colorScheme.error,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    res.text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: res.ok
                                          ? palette.inkSoft
                                          : Theme.of(context).colorScheme.error,
                                    ),
                                  ),
                                ),
                              ],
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
