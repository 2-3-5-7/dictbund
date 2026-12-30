// The prompt templates AI dictionaries share: a list to add to, a page for
// each, and the field that chooses one in a dictionary.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/entry_actions.dart";
import "package:dictbund/ui/strings.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

Future<void> openPromptTemplates(BuildContext context) {
  final page = MaterialPageRoute<void>(builder: (_) => const _PromptList());
  return Navigator.of(context).push(page);
}

/// Opens the template [id], or a new one that gets this id.
Future<void> _openPrompt(BuildContext context, String id) {
  final page = MaterialPageRoute<void>(builder: (_) => _PromptPage(id));
  return Navigator.of(context).push(page);
}

class _PromptList extends ConsumerWidget {
  const _PromptList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final library = ref.watch(libraryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.prompt)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (library.prompts.isNotEmpty)
                    Card(
                      child: Column(
                        children: [
                          for (final (i, p) in library.prompts.indexed) ...[
                            if (i > 0) const Divider(indent: 16, endIndent: 16),
                            ListTile(
                              title: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                p.text.trim().replaceAll(RegExp(r"\s+"), " "),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () =>
                                  unawaited(_openPrompt(context, p.id)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey("promptListAdd"),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(s.promptAdd),
                      onPressed: () => unawaited(_openPrompt(context, newId())),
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

/// One template. It is saved on leaving rather than while typing, as open
/// chat pages ask again whenever their question changes.
class _PromptPage extends ConsumerStatefulWidget {
  const _PromptPage(this.id);
  final String id;

  @override
  ConsumerState<_PromptPage> createState() => _PromptPageState();
}

class _PromptPageState extends ConsumerState<_PromptPage> {
  late final _library = ref.read(libraryProvider.notifier);
  late final _old = ref.read(libraryProvider).prompt(widget.id);
  late final _name = TextEditingController(text: _old?.name);
  late final _text = TextEditingController(text: _old?.text);
  late final AppLifecycleListener _lifecycle;
  late Strings _strings;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    // The app may be closed from the background without another word.
    _lifecycle = AppLifecycleListener(onHide: _save);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strings = Strings.of(context);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    if (_deleted) return;
    final saved = ref.read(libraryProvider).prompt(widget.id);
    final name = _name.text.trim();
    if (saved == null && name.isEmpty && _text.text.trim().isEmpty) return;
    final next = PromptTemplate(
      id: widget.id,
      name: name.isEmpty ? _strings.promptUnnamed : name,
      text: _text.text,
    );
    if (next != saved) unawaited(_library.change((l) => l.putPrompt(next)));
  }

  Future<void> _delete() async {
    final s = _strings;
    final users = ref.read(libraryProvider).dictionariesAsking(widget.id);
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: users.isEmpty ? Text(s.promptDelete) : null,
        content: users.isEmpty
            ? null
            : Text(s.promptInUse([for (final d in users) d.fullName])),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(users.isEmpty ? s.cancel : s.gotIt),
          ),
          if (users.isEmpty)
            FilledButton(
              key: const ValueKey("promptDeleteConfirm"),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(s.delete),
            ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    _deleted = true;
    unawaited(_library.change((l) => l.removePrompt(widget.id)));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _save();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_old == null ? s.promptAdd : s.promptEdit),
          actions: [
            if (_old != null)
              EditorActions(onDelete: () => unawaited(_delete())),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: editorWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey("promptName"),
                      controller: _name,
                      decoration: InputDecoration(labelText: s.name),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey("promptText"),
                      controller: _text,
                      minLines: 8,
                      maxLines: null,
                      decoration: InputDecoration(
                        labelText: s.promptText,
                        alignLabelWithHint: true,
                        helperText: s.promptHelp,
                        helperMaxLines: 3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chooses the template of a dictionary, and opens it or a new one.
class PromptField extends ConsumerWidget {
  const PromptField({super.key, required this.value, required this.onChanged});

  /// Id of the chosen template.
  final String value;
  final ValueChanged<String> onChanged;

  Future<void> _add(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final id = newId();
    await _openPrompt(context, id);
    if (context.mounted && container.read(libraryProvider).prompt(id) != null) {
      onChanged(id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final prompts = ref.watch(libraryProvider.select((l) => l.prompts));
    final known = prompts.any((p) => p.id == value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          // The field keeps its own choice, so a new one needs a new field.
          key: ValueKey("promptField_$value"),
          initialValue: known ? value : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: s.prompt,
            errorText: known ? null : s.promptMissing,
          ),
          items: [
            for (final p in prompts)
              DropdownMenuItem(
                value: p.id,
                child: Text(p.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (known)
              TextButton.icon(
                key: const ValueKey("promptEdit"),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(s.promptEdit),
                onPressed: () => unawaited(_openPrompt(context, value)),
              ),
            TextButton.icon(
              key: const ValueKey("promptAdd"),
              icon: const Icon(Icons.add, size: 18),
              label: Text(s.promptAdd),
              onPressed: () => unawaited(_add(context)),
            ),
          ],
        ),
      ],
    );
  }
}
