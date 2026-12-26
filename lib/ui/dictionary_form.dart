import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/ui/source_fields.dart";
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
  late final WebDictionaryConfig? _old = widget.existing?.web;
  bool get _isChat => widget.kind == DictionaryKind.chat;
  late WebDictionaryApi _api =
      _old?.api ?? const WebDictionaryApi(manual: true);
  late MdxFiles? _files = widget.existing?.mdx;
  bool _busy = false;
  String? _error;

  late final _name = TextEditingController(text: widget.existing?.name);
  late final _url = TextEditingController(text: _old?.urlTemplate);
  late final _input = TextEditingController(
    text: _old?.chat?.inputSelector ?? (_isChat ? "textarea" : ""),
  );
  late final _submit = TextEditingController(text: _old?.chat?.submitSelector);
  late final _prompt = TextEditingController(text: _old?.chat?.prompt);
  late final _sentencePrompt = TextEditingController(
    text: _old?.chat?.translationPrompt,
  );
  late final _css = TextEditingController(text: _old?.css);
  late bool _richEditor = _old?.chat?.richEditor ?? false;
  late bool _autoSend = _old?.chat?.autoSend ?? false;
  late bool _adBlock = _old?.adBlock ?? true;
  String? _nameError;
  String? _urlError;
  String? _inputError;

  @override
  void dispose() {
    for (final c in [
      _name,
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

  WebDictionaryConfig _config() {
    final base = _old ?? WebDictionaryConfig(urlTemplate: _url.text.trim());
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
                  autoSend: _autoSend,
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
        id: widget.existing?.id ?? "preview",
        name: _name.text,
        web: config,
      ),
      fromForm: true,
    );
    if (mounted && text != null) _css.text = text;
  }

  Future<void> _save() async {
    final s = Strings.of(context);
    final name = _name.text.trim();
    setState(() {
      _nameError = name.isEmpty ? s.nameMissing : null;
      _error = null;
    });
    if (_nameError != null || _busy) return;
    final existing = widget.existing;
    final notifier = ref.read(libraryProvider.notifier);
    final entry = existing ?? DictionaryEntry(id: newId(), name: name);
    late DictionaryEntry next;
    switch (widget.kind) {
      case DictionaryKind.local:
        if (_files == null) {
          setState(() => _error = s.mdxPick);
          return;
        }
        setState(() => _busy = true);
        try {
          final imported = await MdxImporter.prepare(_files!, existing?.mdx);
          next = entry.copyWith(name: name, mdx: imported);
        } catch (_) {
          if (mounted) {
            setState(() {
              _busy = false;
              _error = s.mdxInvalid;
            });
          }
          return;
        }
      case DictionaryKind.api:
        final config = (_old ?? const WebDictionaryConfig(urlTemplate: ""))
            .copyWith(api: () => _api.copyWith(model: _api.model.trim()));
        next = entry.copyWith(name: name, web: config);
      case DictionaryKind.web || DictionaryKind.chat:
        final config = _config();
        setState(() {
          _urlError = switch (validateWebDictionaryUrl(
            config.urlTemplate,
            needsPlaceholder: !_isChat,
          )) {
            WebDictionaryUrlProblem.notHttp => s.urlNotHttp,
            WebDictionaryUrlProblem.noPlaceholder => s.urlNoPlaceholder,
            _ => null,
          };
          _inputError = _isChat && _input.text.trim().isEmpty
              ? s.inputSelectorMissing
              : null;
        });
        if (_urlError != null || _inputError != null) return;
        next = entry.copyWith(name: name, web: config);
    }
    if (!mounted) return;
    setState(() => _busy = true);
    await notifier.change(
      (l) =>
          existing == null ? l.addDictionary(next) : l.updateDictionary(next),
    );
    if (mounted && existing?.mdx != null) {
      await MdxImporter.release(existing!.mdx, ref.read(libraryProvider));
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final s = Strings.of(context);
    final existing = widget.existing!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.deleteDictionaryQuestion(existing.name)),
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
    await ref
        .read(libraryProvider.notifier)
        .change((l) => l.removeDictionary(existing.id));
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
    onChanged: (v) => setState(() => onChanged(v)),
  );

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final title = widget.existing != null
        ? s.editDictionary
        : switch (widget.kind) {
            DictionaryKind.web => s.newWebDictionary,
            DictionaryKind.chat => s.newChatDictionary,
            DictionaryKind.api => s.kindApi,
            DictionaryKind.local => s.kindLocal,
          };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (widget.existing != null)
            TextButton(
              key: const ValueKey("formDelete"),
              onPressed: _busy ? null : () => unawaited(_delete()),
              child: Text(s.delete),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const ValueKey("formSave"),
              onPressed: _busy ? null : () => unawaited(_save()),
              child: Text(s.save),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              _field(
                _name,
                s.name,
                error: _nameError,
                key: const ValueKey("formName"),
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
                  onChanged: (v) => setState(() => _api = v),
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
                  _switch(s.autoSend, s.autoSendHelp, _autoSend, (v) {
                    _autoSend = v;
                  }),
                  const SizedBox(height: 8),
                  _field(
                    _input,
                    s.inputSelector,
                    help: s.inputSelectorHelp,
                    error: _inputError,
                  ),
                  _field(_submit, s.submitSelector, help: s.submitSelectorHelp),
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
    );
  }
}
