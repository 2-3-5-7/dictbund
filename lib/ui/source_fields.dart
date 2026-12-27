import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

class ApiFields extends ConsumerStatefulWidget {
  const ApiFields({super.key, required this.value, required this.onChanged});
  final WebDictionaryApi value;
  final ValueChanged<WebDictionaryApi> onChanged;

  @override
  ConsumerState<ApiFields> createState() => _ApiFieldsState();
}

class _ApiFieldsState extends ConsumerState<ApiFields> {
  static final Map<AiService, List<String>> _sessionModels = {};

  late final TextEditingController _modelController = TextEditingController(
    text: widget.value.model,
  );
  late final TextEditingController _extraParamsController =
      TextEditingController(text: widget.value.extraParams);
  AiRequest? _activeFetch;
  AiRequest? _activeTest;
  bool _fetchingModels = false;
  bool _testing = false;
  bool _extraParamsInvalid = false;
  String? _fetchError;
  ({bool ok, String text})? _testResult;

  String get _effectiveProvider => widget.value.provider.trim().isEmpty
      ? AiService.openrouter.name
      : widget.value.provider.trim();

  @override
  void didUpdateWidget(ApiFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value.model != _modelController.text) {
      _modelController.value = TextEditingValue(
        text: widget.value.model,
        selection: TextSelection.collapsed(offset: widget.value.model.length),
      );
    }
    if (!_extraParamsInvalid &&
        widget.value.extraParams != _extraParamsController.text) {
      _extraParamsController.value = TextEditingValue(
        text: widget.value.extraParams,
        selection: TextSelection.collapsed(
          offset: widget.value.extraParams.length,
        ),
      );
    }
    if (widget.value.provider != oldWidget.value.provider) {
      _fetchError = null;
      _testResult = null;
    }
  }

  @override
  void dispose() {
    _activeFetch?.close();
    _activeTest?.close();
    _modelController.dispose();
    _extraParamsController.dispose();
    super.dispose();
  }

  Future<({AiService service, AiProfile profile})?> _loadValidProfile(
    Strings s,
  ) async {
    final service = AiService.find(_effectiveProvider);
    if (service == null) return null;
    final profile = await ref.read(aiProfilesProvider).read(service);
    if (profile == null || !AiProfile.validEndpoint(profile.endpoint)) {
      return null;
    }
    if (profile.key.trim().isEmpty && service != AiService.custom) {
      return null;
    }
    return (service: service, profile: profile);
  }

  Future<void> _fetchAndPickModel({bool forceRefresh = false}) async {
    if (_fetchingModels) return;
    final s = Strings.of(context);
    final resolved = await _loadValidProfile(s);
    if (!mounted) return;
    if (resolved == null) {
      setState(() => _fetchError = s.apiCheck);
      return;
    }
    final cached = _sessionModels[resolved.service];
    if (!forceRefresh && cached != null && cached.isNotEmpty) {
      await _openModelPicker(resolved.service, resolved.profile, cached);
      return;
    }
    final models = await _requestModels(resolved.service, resolved.profile);
    if (!mounted || models == null) return;
    await _openModelPicker(resolved.service, resolved.profile, models);
  }

  Future<List<String>?> _requestModels(
    AiService service,
    AiProfile profile,
  ) async {
    final s = Strings.of(context);
    _activeFetch?.close();
    final req = AiRequest(ref.read(aiProfilesProvider));
    _activeFetch = req;
    setState(() {
      _fetchingModels = true;
      _fetchError = null;
    });
    try {
      final models = await req.fetchModels(service, profile);
      if (!mounted || _activeFetch != req) return null;
      _sessionModels[service] = models;
      if (models.isEmpty) {
        setState(() => _fetchError = s.apiNoModels);
        return null;
      }
      return models;
    } on ApiStatus catch (e) {
      if (!mounted || _activeFetch != req) return null;
      setState(() => _fetchError = s.apiTestFailed(e.summary));
      return null;
    } on AiFailure catch (f) {
      if (!mounted || _activeFetch != req) return null;
      final msg = switch (f) {
        AiFailure.network => s.apiNetwork,
        AiFailure.response => s.apiResponse,
        AiFailure.setup => s.apiCheck,
      };
      setState(() => _fetchError = s.apiTestFailed(msg));
      return null;
    } catch (_) {
      if (!mounted || _activeFetch != req) return null;
      setState(() => _fetchError = s.apiTestFailed(s.apiNetwork));
      return null;
    } finally {
      if (_activeFetch == req) _activeFetch = null;
      if (mounted) setState(() => _fetchingModels = false);
    }
  }

  Future<void> _openModelPicker(
    AiService service,
    AiProfile profile,
    List<String> initialModels,
  ) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => _ModelPickerDialog(
        service: service,
        initialModels: initialModels,
        selectedModel: _modelController.text.trim(),
        onRefresh: () async {
          final req = AiRequest(ref.read(aiProfilesProvider));
          final fresh = await req.fetchModels(service, profile);
          _sessionModels[service] = fresh;
          return fresh;
        },
      ),
    );
    if (!mounted || picked == null) return;
    _modelController.text = picked;
    setState(() {
      _fetchError = null;
      _testResult = null;
    });
    widget.onChanged(
      widget.value.copyWith(provider: _effectiveProvider, model: picked),
    );
  }

  Future<void> _testDictionary() async {
    if (_testing) return;
    final s = Strings.of(context);
    final model = _modelController.text.trim();
    if (model.isEmpty) {
      setState(() => _testResult = (ok: false, text: s.apiModelMissing));
      return;
    }
    final parsedExtra = parseApiExtraParams(_extraParamsController.text);
    if (parsedExtra == null) {
      setState(() {
        _extraParamsInvalid = true;
        _testResult = (ok: false, text: s.apiExtraParamsInvalid);
      });
      return;
    }
    final resolved = await _loadValidProfile(s);
    if (!mounted) return;
    if (resolved == null) {
      setState(() => _testResult = (ok: false, text: s.apiCheck));
      return;
    }
    _activeTest?.close();
    final req = AiRequest(ref.read(aiProfilesProvider));
    _activeTest = req;
    final sw = Stopwatch()..start();
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final raw = await req.lookupResolved((
        service: resolved.service,
        profile: resolved.profile,
        model: model,
        reasoningEffort: normalizeReasoningEffort(widget.value.reasoningEffort),
        extraParams: parsedExtra,
      ), "Reply with OK.");
      if (!mounted || _activeTest != req) return;
      final compact = raw.replaceAll(RegExp(r"\s+"), " ").trim();
      final preview = compact.length > 24
          ? "${compact.substring(0, 24)}…"
          : (compact.isEmpty ? "OK" : compact);
      setState(() {
        _testResult = (
          ok: true,
          text: s.apiTestOk(sw.elapsedMilliseconds, preview),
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

  Widget _buildPromptCard({
    required Palette palette,
    required Strings s,
    required String title,
    required Key promptKey,
    required String promptLabel,
    required String promptHelp,
    required String initialPrompt,
    required ValueChanged<String> onPromptChanged,
    required Key reasoningKey,
    required String reasoningValue,
    required ValueChanged<String> onReasoningChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: palette.raised.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: promptKey,
            initialValue: initialPrompt,
            minLines: 2,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: promptLabel,
              helperText: promptHelp,
              helperMaxLines: 3,
            ),
            onChanged: onPromptChanged,
          ),
          const SizedBox(height: 12),
          Text(
            s.apiReasoning,
            style: TextStyle(fontSize: 12, color: palette.inkSoft),
          ),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            key: reasoningKey,
            showSelectedIcon: false,
            style: const ButtonStyle(
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
            segments: [
              ButtonSegment(value: "", label: Text(s.apiReasoningAuto)),
              ButtonSegment(value: "off", label: Text(s.apiReasoningOff)),
              ButtonSegment(value: "low", label: Text(s.apiReasoningLow)),
              ButtonSegment(value: "medium", label: Text(s.apiReasoningMedium)),
              ButtonSegment(value: "high", label: Text(s.apiReasoningHigh)),
            ],
            selected: {reasoningValue},
            onSelectionChanged: (selection) {
              if (selection.isEmpty) return;
              onReasoningChanged(selection.first);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final provider = _effectiveProvider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey("apiProviderField"),
          initialValue: provider,
          decoration: InputDecoration(labelText: s.service),
          isExpanded: true,
          items: [
            for (final item in AiService.values)
              DropdownMenuItem(
                value: item.name,
                child: Text(aiServiceLabel(s, item)),
              ),
            if (!AiService.values.any((v) => v.name == provider))
              DropdownMenuItem(value: provider, child: Text(provider)),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _fetchError = null;
              _testResult = null;
            });
            widget.onChanged(widget.value.copyWith(provider: v));
          },
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: Text(s.apiSettings),
            onPressed: () => openApiSettings(context, provider),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey("apiDictModelField"),
                controller: _modelController,
                autocorrect: false,
                decoration: InputDecoration(labelText: s.apiModel),
                onChanged: (v) {
                  if (_testResult != null) setState(() => _testResult = null);
                  widget.onChanged(
                    widget.value.copyWith(provider: provider, model: v),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: const ValueKey("apiFetchModelsBtn"),
              onPressed: _fetchingModels
                  ? null
                  : () => unawaited(_fetchAndPickModel()),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_fetchingModels) ...[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    _fetchingModels ? s.apiFetchingModels : s.apiFetchModels,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_fetchError != null)
          Padding(
            key: const ValueKey("apiFetchError"),
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _fetchError!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: 18),
        _buildPromptCard(
          palette: palette,
          s: s,
          title: s.apiWordSection,
          promptKey: const ValueKey("apiPrompt"),
          promptLabel: s.prompt,
          promptHelp: s.promptHelp,
          initialPrompt: widget.value.prompt,
          onPromptChanged: (v) => widget.onChanged(
            widget.value.copyWith(provider: provider, prompt: v),
          ),
          reasoningKey: const ValueKey("apiReasoningField"),
          reasoningValue: normalizeReasoningEffort(
            widget.value.reasoningEffort,
          ),
          onReasoningChanged: (v) {
            if (_testResult != null) setState(() => _testResult = null);
            widget.onChanged(
              widget.value.copyWith(provider: provider, reasoningEffort: v),
            );
          },
        ),
        const SizedBox(height: 14),
        _buildPromptCard(
          palette: palette,
          s: s,
          title: s.apiSentenceSection,
          promptKey: const ValueKey("apiSentencePrompt"),
          promptLabel: s.sentencePrompt,
          promptHelp: s.sentencePromptHelp,
          initialPrompt: widget.value.translationPrompt,
          onPromptChanged: (v) => widget.onChanged(
            widget.value.copyWith(provider: provider, translationPrompt: v),
          ),
          reasoningKey: const ValueKey("apiSentenceReasoningField"),
          reasoningValue: normalizeReasoningEffort(
            widget.value.sentenceReasoningEffort,
          ),
          onReasoningChanged: (v) {
            if (_testResult != null) setState(() => _testResult = null);
            widget.onChanged(
              widget.value.copyWith(
                provider: provider,
                sentenceReasoningEffort: v,
              ),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 2),
          child: Text(
            s.apiReasoningHelp,
            style: TextStyle(fontSize: 12, color: palette.inkSoft),
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          key: const ValueKey("apiExtraParamsField"),
          controller: _extraParamsController,
          autocorrect: false,
          minLines: 2,
          maxLines: 6,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: palette.ink,
            fontFamily: "Consolas",
            fontFamilyFallback: const ["JetBrains Mono", "monospace"],
          ),
          decoration: InputDecoration(
            labelText: s.apiExtraParams,
            hintText: '{"provider": {"sort": "latency"}}',
            helperText: s.apiExtraParamsHelp,
            helperMaxLines: 3,
            errorText: _extraParamsInvalid ? s.apiExtraParamsInvalid : null,
          ),
          onChanged: (v) {
            final parsed = parseApiExtraParams(v);
            final invalid = parsed == null;
            if (invalid != _extraParamsInvalid || _testResult != null) {
              setState(() {
                _extraParamsInvalid = invalid;
                _testResult = null;
              });
            }
            if (!invalid) {
              widget.onChanged(
                widget.value.copyWith(provider: provider, extraParams: v),
              );
            }
          },
        ),
        const SizedBox(height: 20),
        OutlinedButton(
          key: const ValueKey("apiDictTestBtn"),
          onPressed: _testing ? null : () => unawaited(_testDictionary()),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_testing) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
              ],
              Text(_testing ? s.apiTesting : s.apiTest),
            ],
          ),
        ),
        if (_testResult case final res?)
          Padding(
            key: const ValueKey("apiDictTestResult"),
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    res.ok ? Icons.check_circle_outline : Icons.error_outline,
                    size: 14,
                    color: res.ok
                        ? const Color(0xFF5A7A58)
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SelectableText(
                    res.text,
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
    );
  }
}

class _ModelPickerDialog extends StatefulWidget {
  const _ModelPickerDialog({
    required this.service,
    required this.initialModels,
    required this.selectedModel,
    required this.onRefresh,
  });

  final AiService service;
  final List<String> initialModels;
  final String selectedModel;
  final Future<List<String>> Function() onRefresh;

  @override
  State<_ModelPickerDialog> createState() => _ModelPickerDialogState();
}

class _ModelPickerDialogState extends State<_ModelPickerDialog> {
  final _search = TextEditingController();
  late List<String> _models = widget.initialModels;
  bool _refreshing = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final fresh = await widget.onRefresh();
      if (!mounted) return;
      setState(() => _models = fresh);
    } on ApiStatus catch (e) {
      if (!mounted) return;
      setState(() => _error = Strings.of(context).apiTestFailed(e.summary));
    } catch (_) {
      if (!mounted) return;
      final s = Strings.of(context);
      setState(() => _error = s.apiTestFailed(s.apiNetwork));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final query = _search.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _models
        : _models.where((id) => id.toLowerCase().contains(query)).toList();
    final screen = MediaQuery.sizeOf(context);
    final width = (screen.width - 64).clamp(260.0, 460.0);
    final height = (screen.height * 0.56).clamp(240.0, 440.0);

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      title: Row(
        children: [
          Expanded(
            child: Text(
              "${s.apiPickModel} · ${aiServiceLabel(s, widget.service)}",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16),
            ),
          ),
          IconButton(
            tooltip: s.apiFetchModels,
            onPressed: _refreshing ? null : () => unawaited(_refresh()),
            icon: _refreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 18),
          ),
        ],
      ),
      content: SizedBox(
        width: width,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey("apiModelSearchField"),
              controller: _search,
              autofocus: true,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: s.apiSearchModels,
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 6, left: 2),
              child: Text(
                _error ?? "${filtered.length} / ${_models.length}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: _error != null
                      ? Theme.of(context).colorScheme.error
                      : palette.inkSoft,
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        s.apiNoModels,
                        style: TextStyle(fontSize: 14, color: palette.inkSoft),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final id = filtered[idx];
                        final selected = id == widget.selectedModel;
                        return ListTile(
                          dense: true,
                          selected: selected,
                          selectedTileColor: palette.raised,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 0,
                          ),
                          title: Text(
                            id,
                            style: TextStyle(
                              fontSize: 14,
                              color: palette.ink,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          trailing: selected
                              ? Icon(Icons.check, size: 16, color: palette.ink)
                              : null,
                          onTap: () => Navigator.of(ctx).pop(id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
      ],
    );
  }
}

class MdxFields extends StatelessWidget {
  const MdxFields({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onError,
  });
  final MdxFiles? value;
  final ValueChanged<MdxFiles> onChanged;
  final ValueChanged<String> onError;

  Future<void> _pick(Strings s, {bool resources = false}) async {
    try {
      final files = await MdxImporter.pick(resources: resources);
      if (files.isEmpty) return;
      final mdx = files.where(
        (f) => p.extension(f.path).toLowerCase() == ".mdx",
      );
      final mdd = files.where(
        (f) => p.extension(f.path).toLowerCase() == ".mdd",
      );
      if (mdx.length != (resources ? 0 : 1) ||
          mdx.length + mdd.length != files.length) {
        onError(s.mdxPick);
        return;
      }
      onChanged(
        MdxFiles(
          resources ? value!.path : mdx.single.path,
          {
            if (resources) ...value!.resources,
            for (final f in mdd) f.path,
          }.toList(),
        ),
      );
    } catch (_) {
      onError(s.mdxInvalid);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final selected = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.mdxHint),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => _pick(s),
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(s.chooseMdx),
        ),
        if (selected != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(p.basename(selected.path)),
          ),
          for (final file in selected.resources)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.basename(file)),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: s.delete,
                onPressed: () => onChanged(
                  MdxFiles(
                    selected.path,
                    selected.resources.where((x) => x != file).toList(),
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: () => _pick(s, resources: true),
            child: Text(s.chooseMdd),
          ),
        ],
      ],
    );
  }
}
