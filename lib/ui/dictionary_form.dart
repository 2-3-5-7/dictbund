import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/ui/source_fields.dart";
import "package:dictbund/ui/css_code_controller.dart";
import "package:dictbund/ui/css_workbench.dart";
import "package:path/path.dart" as p;
import "package:dictbund/ui/strings.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class DictionaryForm extends ConsumerStatefulWidget {
  final DictionaryEntry? existing;

  final DictionaryKind kind;
  const DictionaryForm({super.key, this.existing, required this.kind});

  @override
  ConsumerState<DictionaryForm> createState() => _DictionaryFormState();
}

class _DictionaryFormState extends ConsumerState<DictionaryForm> {
  late final _libraryNotifier = ref.read(libraryProvider.notifier);
  late final WebDictionaryConfig? _old = widget.existing?.web;
  bool get _isChat => widget.kind == DictionaryKind.chat;
  late WebDictionaryApi _api = _initialApi();

  WebDictionaryApi _initialApi() {
    final old = _old?.api;
    if (old == null) {
      return WebDictionaryApi(provider: AiService.openrouter.name);
    }
    if (old.provider.trim().isEmpty) {
      return old.copyWith(provider: AiService.openrouter.name, manual: false);
    }
    return old.copyWith(manual: false);
  }

  late MdxFiles? _files = widget.existing?.mdx;
  DictionaryEntry? _savedEntry;
  bool _busy = false;
  bool _saving = false;
  bool _saveAgain = false;
  bool _dirty = false;
  bool _deleted = false;
  bool _touchedName = false;
  bool _touchedUrl = false;
  bool _touchedInput = false;
  Timer? _saveTimer;
  String? _error;

  late final _name = TextEditingController(text: widget.existing?.name);
  late final _label = TextEditingController(text: widget.existing?.label);
  late final _url = TextEditingController(text: _old?.urlTemplate);
  late final _input = TextEditingController(
    text: _old?.chat?.inputSelector ?? (_isChat ? "textarea" : ""),
  );
  late final _submit = TextEditingController(text: _old?.chat?.submitSelector);
  late final _prompt = TextEditingController(text: _old?.chat?.prompt);
  late final _sentencePrompt = TextEditingController(
    text: _old?.chat?.translationPrompt,
  );
  late final _css = CssCodeEditingController(text: _old?.css);
  late bool _richEditor = _old?.chat?.richEditor ?? false;
  late bool _adBlock = _old?.adBlock ?? true;
  String? _nameError;
  String? _urlError;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _savedEntry = widget.existing;
    _name.addListener(_onNameChanged);
    _url.addListener(_onUrlChanged);
    _input.addListener(_onInputChanged);
    for (final c in [_label, _submit, _prompt, _sentencePrompt, _css]) {
      c.addListener(_scheduleSave);
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_dirty && !_deleted && widget.kind != DictionaryKind.local) {
      _flushOnDispose();
    }
    _name.removeListener(_onNameChanged);
    _url.removeListener(_onUrlChanged);
    _input.removeListener(_onInputChanged);
    for (final c in [_label, _submit, _prompt, _sentencePrompt, _css]) {
      c.removeListener(_scheduleSave);
    }
    for (final c in [
      _name,
      _label,
      _url,
      _input,
      _submit,
      _prompt,
      _sentencePrompt,
      _css,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onNameChanged() {
    _touchedName = true;
    _scheduleSave();
  }

  void _onUrlChanged() {
    _touchedUrl = true;
    _scheduleSave();
  }

  void _onInputChanged() {
    _touchedInput = true;
    _scheduleSave();
  }

  void _scheduleSave() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_commitSave());
    });
  }

  void _saveNow() {
    _dirty = true;
    _saveTimer?.cancel();
    unawaited(_commitSave());
  }

  WebDictionaryConfig _config() {
    final base =
        _savedEntry?.web ??
        _old ??
        WebDictionaryConfig(urlTemplate: _url.text.trim());
    return base.copyWith(
      urlTemplate: _url.text.trim(),
      css: _css.text,
      adBlock: _adBlock,
      chat: () => _isChat
          ? (base.chat ?? WebDictionaryChat(inputSelector: _input.text.trim()))
                .copyWith(
                  inputSelector: _input.text.trim(),
                  submitSelector: _submit.text.trim(),
                  prompt: _prompt.text,
                  translationPrompt: _sentencePrompt.text,
                  richEditor: _richEditor,
                  autoSend: true,
                )
          : null,
    );
  }

  Future<void> _previewCss() async {
    final s = Strings.of(context);
    final config = _config();
    final problem = validateWebDictionaryUrl(
      config.urlTemplate,
      needsPlaceholder: !_isChat,
    );
    if (problem != null) {
      setState(
        () => _urlError = problem == WebDictionaryUrlProblem.notHttp
            ? s.urlNotHttp
            : s.urlNoPlaceholder,
      );
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_urlError!)));
      return;
    }
    setState(() => _urlError = null);
    final text = await openCssWorkbench(
      context,
      DictionaryEntry(
        id: _savedEntry?.id ?? "preview",
        name: _name.text,
        label: _label.text.trim(),
        web: config,
      ),
      fromForm: true,
    );
    if (mounted && text != null) {
      _css.text = text;
      _saveNow();
    }
  }

  DictionaryEntry? _buildNonLocalEntry() {
    final name = _name.text.trim();
    if (name.isEmpty) return null;
    final label = _label.text.trim();
    final entry =
        _savedEntry ?? DictionaryEntry(id: newId(), name: name, label: label);
    switch (widget.kind) {
      case DictionaryKind.local:
        return null;
      case DictionaryKind.api:
        final config =
            (_savedEntry?.web ??
                    _old ??
                    const WebDictionaryConfig(urlTemplate: ""))
                .copyWith(
                  api: () => _api.copyWith(
                    provider: _api.provider.trim().isEmpty
                        ? AiService.openrouter.name
                        : _api.provider.trim(),
                    model: _api.model.trim(),
                    manual: false,
                  ),
                );
        return entry.copyWith(name: name, label: label, web: config);
      case DictionaryKind.web || DictionaryKind.chat:
        final config = _config();
        if (validateWebDictionaryUrl(
              config.urlTemplate,
              needsPlaceholder: !_isChat,
            ) !=
            null) {
          return null;
        }
        if (_isChat && _input.text.trim().isEmpty) return null;
        return entry.copyWith(name: name, label: label, web: config);
    }
  }

  Future<void> _commitSave() async {
    if (_deleted || !_dirty) return;
    if (_saving) {
      _saveAgain = true;
      return;
    }
    _saving = true;
    try {
      while (_dirty && !_deleted) {
        if (!mounted) break;
        _saveAgain = false;
        final s = Strings.of(context);
        final name = _name.text.trim();
        final showNameErr =
            name.isEmpty && (_savedEntry != null || _touchedName);
        String? nextUrlErr;
        String? nextInputErr;
        if (widget.kind == DictionaryKind.web ||
            widget.kind == DictionaryKind.chat) {
          final problem = validateWebDictionaryUrl(
            _url.text.trim(),
            needsPlaceholder: !_isChat,
          );
          if (problem != null && (_savedEntry != null || _touchedUrl)) {
            nextUrlErr = problem == WebDictionaryUrlProblem.notHttp
                ? s.urlNotHttp
                : s.urlNoPlaceholder;
          }
          if (_isChat &&
              _input.text.trim().isEmpty &&
              (_savedEntry != null || _touchedInput)) {
            nextInputErr = s.inputSelectorMissing;
          }
        }
        if (mounted) {
          setState(() {
            _nameError = showNameErr ? s.nameMissing : null;
            _urlError = nextUrlErr;
            _inputError = nextInputErr;
            _error = null;
          });
        }

        if (name.isEmpty) {
          _dirty = false;
          break;
        }

        final existing = _savedEntry;
        late DictionaryEntry next;
        MdxFiles? replacedMdx;
        if (widget.kind == DictionaryKind.local) {
          if (_files == null) {
            if (mounted && (_savedEntry != null || _touchedName)) {
              setState(() => _error = s.mdxPick);
            }
            _dirty = false;
            break;
          }
          final label = _label.text.trim();
          final entry =
              existing ??
              DictionaryEntry(id: newId(), name: name, label: label);
          if (_files != existing?.mdx) {
            if (mounted) setState(() => _busy = true);
            try {
              final imported = await MdxImporter.prepare(
                _files!,
                existing?.mdx,
              );
              replacedMdx = existing?.mdx;
              _files = imported;
              next = entry.copyWith(name: name, label: label, mdx: imported);
            } catch (_) {
              if (mounted) {
                setState(() {
                  _busy = false;
                  _error = s.mdxInvalid;
                });
              }
              _dirty = false;
              break;
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          } else {
            next = entry.copyWith(name: name, label: label, mdx: _files);
          }
        } else {
          final built = _buildNonLocalEntry();
          if (built == null) {
            _dirty = false;
            break;
          }
          next = built;
        }

        if (_deleted) break;
        final isNew = _savedEntry == null;
        _savedEntry = next;
        _dirty = false;
        if (mounted && isNew) setState(() {});
        await _libraryNotifier.change(
          (l) => isNew ? l.addDictionary(next) : l.updateDictionary(next),
        );
        if (mounted && replacedMdx != null) {
          await MdxImporter.release(replacedMdx, ref.read(libraryProvider));
        }
        if (!_saveAgain) break;
      }
    } finally {
      _saving = false;
    }
  }

  void _flushOnDispose() {
    final next = _buildNonLocalEntry();
    if (next == null) return;
    final isNew = _savedEntry == null;
    _savedEntry = next;
    _dirty = false;
    unawaited(
      _libraryNotifier.change(
        (l) => isNew ? l.addDictionary(next) : l.updateDictionary(next),
      ),
    );
  }

  Future<void> _delete() async {
    final s = Strings.of(context);
    final existing = _savedEntry;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.deleteDictionaryQuestion(existing.fullName)),
        content: Text(s.deleteDictionaryNote),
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
    _deleted = true;
    _dirty = false;
    _saveTimer?.cancel();
    await _libraryNotifier.change((l) => l.removeDictionary(existing.id));
    if (mounted) {
      await MdxImporter.release(existing.mdx, ref.read(libraryProvider));
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? help,
    String? error,
    int lines = 1,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextField(
      key: key,
      controller: controller,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 4,
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        helperMaxLines: 3,
        errorText: error,
      ),
    ),
  );

  Widget _switch(
    String title,
    String? help,
    bool value,
    ValueChanged<bool> onChanged,
  ) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: help == null ? null : Text(help),
    value: value,
    onChanged: (v) {
      setState(() => onChanged(v));
      _saveNow();
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final title = widget.existing != null
        ? s.editDictionary
        : switch (widget.kind) {
            DictionaryKind.web => s.newWebDictionary,
            DictionaryKind.chat => s.newChatDictionary,
            DictionaryKind.api => s.newApiDictionary,
            DictionaryKind.local => s.newLocalDictionary,
          };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (_savedEntry != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                key: const ValueKey("formDelete"),
                onPressed: _busy ? null : () => unawaited(_delete()),
                child: Text(s.delete),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                    _name,
                    s.name,
                    error: _nameError,
                    key: const ValueKey("formName"),
                  ),
                  _field(
                    _label,
                    s.dictionaryLabel,
                    help: s.dictionaryLabelHelp,
                    key: const ValueKey("formLabel"),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                  if (widget.kind == DictionaryKind.api)
                    ApiFields(
                      value: _api,
                      onChanged: (v) {
                        setState(() => _api = v);
                        _scheduleSave();
                      },
                    )
                  else if (widget.kind == DictionaryKind.local)
                    MdxFields(
                      value: _files,
                      onError: (v) {
                        if (mounted) setState(() => _error = v);
                      },
                      onChanged: (v) {
                        if (!mounted) return;
                        setState(() {
                          _files = v;
                          _error = null;
                          if (_name.text.trim().isEmpty) {
                            _name.text = p.basenameWithoutExtension(v.path);
                            _nameError = null;
                          }
                        });
                        _saveNow();
                      },
                    )
                  else ...[
                    _field(
                      _url,
                      _isChat ? s.chatUrl : s.urlTemplate,
                      help: _isChat ? s.chatUrlHelp : s.urlTemplateHelp,
                      error: _urlError,
                      key: const ValueKey("formUrl"),
                    ),
                    if (_isChat) ...[
                      _field(_prompt, s.prompt, help: s.promptHelp, lines: 2),
                      _field(
                        _sentencePrompt,
                        s.sentencePrompt,
                        help: s.sentencePromptHelp,
                        lines: 2,
                      ),
                      _field(
                        _input,
                        s.inputSelector,
                        help: s.inputSelectorHelp,
                        error: _inputError,
                      ),
                      _field(
                        _submit,
                        s.submitSelector,
                        help: s.submitSelectorHelp,
                      ),
                      _switch(s.richEditor, null, _richEditor, (v) {
                        _richEditor = v;
                      }),
                    ],
                    _switch(
                      s.adBlock,
                      s.adBlockHelp,
                      _adBlock,
                      (v) => _adBlock = v,
                    ),
                    const SizedBox(height: 20),
                    _field(
                      _css,
                      s.css,
                      help: s.cssHelp,
                      lines: 4,
                      key: const ValueKey("formCss"),
                    ),
                    if (canPreviewCss)
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          key: const ValueKey("previewCss"),
                          onPressed: _previewCss,
                          icon: const Icon(Icons.preview_outlined),
                          label: Text(s.cssPreview),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
