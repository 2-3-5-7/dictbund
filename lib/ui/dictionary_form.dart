// Adding or editing a web dictionary or an AI chat page. The fields most
// people need come first; page style and the rest sit under "More".

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/strings.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class DictionaryForm extends ConsumerStatefulWidget {
  final DictionaryEntry? existing;

  /// For a new dictionary: an AI chat page rather than a web dictionary.
  final bool chat;

  const DictionaryForm({super.key, this.existing, this.chat = false});

  @override
  ConsumerState<DictionaryForm> createState() => _DictionaryFormState();
}

class _DictionaryFormState extends ConsumerState<DictionaryForm> {
  late final WebDictionaryConfig? _old = widget.existing?.web;
  late final bool _isChat = _old?.isChat ?? widget.chat;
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
  late final _space = TextEditingController(text: _old?.spaceReplacement);
  late bool _richEditor = _old?.chat?.richEditor ?? false;
  late bool _autoSend = _old?.chat?.autoSend ?? false;
  late bool _adBlock = _old?.adBlock ?? true;
  late bool _autoDark = _old?.autoDarkMode ?? true;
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
      _space,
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
      spaceReplacement: _space.text,
      adBlock: _adBlock,
      autoDarkMode: _autoDark,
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

  Future<void> _save() async {
    final s = Strings.of(context);
    final name = _name.text.trim();
    final config = _config();
    setState(() {
      _nameError = name.isEmpty ? s.nameMissing : null;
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
    if (_nameError != null || _urlError != null || _inputError != null) {
      return;
    }
    final existing = widget.existing;
    final notifier = ref.read(libraryProvider.notifier);
    if (existing == null) {
      await notifier.change(
        (l) => l.addDictionary(
          DictionaryEntry(id: newId(), name: name, web: config),
        ),
      );
    } else {
      await notifier.change(
        (l) => l.updateDictionary(existing.copyWith(name: name, web: config)),
      );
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
        : _isChat
        ? s.newChatDictionary
        : s.newWebDictionary;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (widget.existing != null)
            TextButton(
              key: const ValueKey("formDelete"),
              onPressed: () => unawaited(_delete()),
              child: Text(s.delete),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const ValueKey("formSave"),
              onPressed: () => unawaited(_save()),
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
              _switch(s.adBlock, s.adBlockHelp, _adBlock, (v) => _adBlock = v),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(s.advanced),
                childrenPadding: const EdgeInsets.only(top: 8),
                children: [
                  _field(_css, s.css, help: s.cssHelp, lines: 4),
                  if (!_isChat)
                    _field(
                      _space,
                      s.spaceReplacement,
                      help: s.spaceReplacementHelp,
                    ),
                  _switch(s.autoDark, s.autoDarkHelp, _autoDark, (v) {
                    _autoDark = v;
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
