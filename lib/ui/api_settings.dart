import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

String aiServiceLabel(Strings s, AiService service) => switch (service) {
  AiService.openrouter => "OpenRouter",
  AiService.deepseek => "DeepSeek",
  AiService.custom => s.serviceCustom,
};

String aiProviderLabel(Strings s, String provider) {
  final service = AiService.find(provider);
  if (service != null) return aiServiceLabel(s, service);
  return provider.trim();
}

Future<void> openApiSettings(BuildContext context, [String id = ""]) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApiSettings(initial: AiService.find(id)),
      ),
    );

class ApiSettings extends ConsumerStatefulWidget {
  const ApiSettings({super.key, this.initial});
  final AiService? initial;
  @override
  ConsumerState<ApiSettings> createState() => _ApiSettingsState();
}

class _ApiSettingsState extends ConsumerState<ApiSettings> {
  late final _profiles = ref.read(aiProfilesProvider);
  final url = TextEditingController(), token = TextEditingController();
  late AiService service;
  bool busy = true, saved = false;
  bool _hydrating = true;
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
    for (final c in [url, token]) {
      c.addListener(_onFieldChanged);
    }
    unawaited(_load(widget.initial ?? AiService.openrouter));
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _activeTest?.close();
    if (_dirty && !busy) {
      _flushOnDispose();
    }
    for (final c in [url, token]) {
      c.removeListener(_onFieldChanged);
      c.dispose();
    }
    super.dispose();
  }

  AiProfile _currentProfile() => AiProfile(url.text.trim(), token.text.trim());

  bool _isValid(AiService target, AiProfile profile) =>
      AiProfile.validEndpoint(profile.endpoint) &&
      (profile.key.isNotEmpty || target == AiService.custom);

  void _onFieldChanged() {
    if (_hydrating) return;
    _dirty = true;
    if (_testResult != null || error != null) {
      setState(() {
        _testResult = null;
        error = null;
      });
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_persistCurrent());
    });
  }

  Future<void> _load(AiService target) async {
    _saveTimer?.cancel();
    _activeTest?.close();
    _activeTest = null;
    if (!busy && _dirty) {
      await _persistCurrent();
    }
    if (!mounted) return;
    setState(() {
      busy = true;
      _testing = false;
      _testResult = null;
      error = null;
    });
    _hydrating = true;
    try {
      final data = await _profiles.read(target);
      if (!mounted) return;
      service = target;
      saved = data != null;
      savedUrl = data?.endpoint;
      url.text = savedUrl ?? target.endpoint;
      token.text = data?.key ?? "";
      _dirty = false;
      setState(() => busy = false);
    } catch (_) {
      // Show the form with the message, so another service can be chosen or
      // the key entered again.
      if (mounted) {
        service = target;
        saved = false;
        savedUrl = null;
        url.text = target.endpoint;
        token.clear();
        _dirty = false;
        setState(() {
          busy = false;
          error = Strings.of(context).apiStorage;
        });
      }
    } finally {
      _hydrating = false;
    }
  }

  Future<bool> _persistCurrent() async {
    if (busy || !_dirty) return true;
    final target = service;
    final profile = _currentProfile();
    if (!_isValid(target, profile)) return false;
    _dirty = false;
    try {
      await _profiles.save(target, profile);
      if (mounted && service == target) {
        setState(() {
          saved = true;
          savedUrl = profile.endpoint;
        });
      }
      return true;
    } catch (_) {
      if (mounted) setState(() => error = Strings.of(context).apiStorage);
      return false;
    }
  }

  void _flushOnDispose() {
    final target = service;
    final profile = _currentProfile();
    if (!_isValid(target, profile)) return;
    _dirty = false;
    unawaited(_profiles.save(target, profile));
  }

  Future<void> _delete() async {
    final s = Strings.of(context);
    if (await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(s.apiReset),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(s.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(s.delete),
                  ),
                ],
              ),
            ) !=
            true ||
        !mounted) {
      return;
    }
    _saveTimer?.cancel();
    _activeTest?.close();
    _dirty = false;
    setState(() {
      busy = true;
      _testing = false;
      _testResult = null;
      error = null;
    });
    try {
      await _profiles.save(service, null);
      if (mounted) await _load(service);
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
    final target = service;
    final profile = _currentProfile();
    if (!_isValid(target, profile)) {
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
        title: Text(s.apiSettings),
        actions: [
          if (!busy && saved)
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
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Text(error!),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<AiService>(
                          initialValue: service,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: s.service),
                          items: [
                            for (final v in AiService.values)
                              DropdownMenuItem(
                                value: v,
                                child: Text(aiServiceLabel(s, v)),
                              ),
                          ],
                          onChanged: _testing
                              ? null
                              : (v) {
                                  if (v != null && v != service) {
                                    unawaited(_load(v));
                                  }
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
                          onChanged: (value) {
                            if (savedUrl != null && value.trim() != savedUrl) {
                              token.clear();
                              savedUrl = null;
                            }
                          },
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
