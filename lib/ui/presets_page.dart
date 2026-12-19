// Presets: sets of dictionaries in order. One is in use on the lookup
// page; some switch in by themselves for words or sentences.

import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class PresetsPage extends ConsumerWidget {
  const PresetsPage({super.key});

  Future<void> _open(BuildContext context, [Preset? preset]) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => PresetForm(existing: preset)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final library = ref.watch(libraryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.presets)),
      floatingActionButton: library.presets.isEmpty
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey("newPreset"),
              onPressed: () => unawaited(_open(context)),
              icon: const Icon(Icons.add),
              label: Text(s.newPreset),
            ),
      body: library.presets.isEmpty
          ? EmptyState(
              title: s.noPresetsTitle,
              message: s.noPresetsMessage,
              actions: [
                if (library.dictionaries.isEmpty)
                  FilledButton(
                    onPressed: () =>
                        unawaited(addBuiltInsAndTell(context, ref)),
                    child: Text(s.addBuiltIns),
                  ),
                OutlinedButton(
                  onPressed: () => unawaited(_open(context)),
                  child: Text(s.newPreset),
                ),
              ],
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    Card(
                      child: Column(
                        children: [
                          for (final (i, preset)
                              in library.presets.indexed) ...[
                            if (i > 0) const Divider(indent: 16, endIndent: 16),
                            _PresetTile(
                              preset: preset,
                              current: preset.id == library.currentPresetId,
                              onEdit: () => unawaited(_open(context, preset)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.noPresetsMessage,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: palette.inkSoft, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _PresetTile extends ConsumerWidget {
  final Preset preset;
  final bool current;
  final VoidCallback onEdit;

  const _PresetTile({
    required this.preset,
    required this.current,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final rule = preset.rule;
    final parts = [
      s.dictionaryCount(preset.dictionaryIds.length),
      if (rule.auto)
        "${s.autoSwitch}: ${switch (rule.kind) {
          PresetTextKind.any => s.textKindAny,
          PresetTextKind.word => s.textKindWord,
          PresetTextKind.sentence => s.textKindSentence,
        }}${rule.language.isEmpty ? "" : " · ${rule.language}"}",
    ];
    return ListTile(
      title: Text(preset.name),
      subtitle: Text(parts.join(" · ")),
      onTap: onEdit,
      trailing: current
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(s.currentPreset),
            )
          : TextButton(
              onPressed: () => unawaited(
                ref
                    .read(libraryProvider.notifier)
                    .change((l) => l.selectPreset(preset.id)),
              ),
              child: Text(s.usePreset),
            ),
    );
  }
}

class PresetForm extends ConsumerStatefulWidget {
  final Preset? existing;

  const PresetForm({super.key, this.existing});

  @override
  ConsumerState<PresetForm> createState() => _PresetFormState();
}

class _PresetFormState extends ConsumerState<PresetForm> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _language = TextEditingController(
    text: widget.existing?.rule.language,
  );
  late bool _auto = widget.existing?.rule.auto ?? false;
  late PresetTextKind _kind = widget.existing?.rule.kind ?? PresetTextKind.any;

  /// Every dictionary: the chosen ones first, in the preset's order.
  late final List<String> _order;
  late final Set<String> _chosen = {...?widget.existing?.dictionaryIds};
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final all = ref.read(libraryProvider).dictionaries.map((d) => d.id);
    _order = [
      for (final id in widget.existing?.dictionaryIds ?? const <String>[])
        if (all.contains(id)) id,
      for (final id in all)
        if (!_chosen.contains(id)) id,
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    _language.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = Strings.of(context);
    final name = _name.text.trim();
    setState(() => _nameError = name.isEmpty ? s.nameMissing : null);
    if (_nameError != null) return;
    final preset = Preset(
      id: widget.existing?.id ?? newId(),
      name: name,
      dictionaryIds: [
        for (final id in _order)
          if (_chosen.contains(id)) id,
      ],
      rule: PresetRule(
        auto: _auto,
        kind: _kind,
        language: _language.text.trim().toLowerCase(),
      ),
    );
    final notifier = ref.read(libraryProvider.notifier);
    await notifier.change(
      (l) => widget.existing == null
          ? l.addPreset(preset)
          : l.updatePreset(preset),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final s = Strings.of(context);
    final existing = widget.existing!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.deletePresetQuestion(existing.name)),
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
        .change((l) => l.removePreset(existing.id));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final library = ref.watch(libraryProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? s.newPreset : s.editPreset),
        actions: [
          if (widget.existing != null)
            TextButton(
              onPressed: () => unawaited(_delete()),
              child: Text(s.delete),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const ValueKey("presetSave"),
              onPressed: () => unawaited(_save()),
              child: Text(s.save),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                sliver: SliverList.list(
                  children: [
                    TextField(
                      key: const ValueKey("presetName"),
                      controller: _name,
                      decoration: InputDecoration(
                        labelText: s.name,
                        errorText: _nameError,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.autoSwitch),
                      subtitle: Text(s.autoSwitchHelp),
                      value: _auto,
                      onChanged: (v) => setState(() => _auto = v),
                    ),
                    if (_auto) ...[
                      SegmentedButton<PresetTextKind>(
                        segments: [
                          ButtonSegment(
                            value: PresetTextKind.any,
                            label: Text(s.textKindAny),
                          ),
                          ButtonSegment(
                            value: PresetTextKind.word,
                            label: Text(s.textKindWord),
                          ),
                          ButtonSegment(
                            value: PresetTextKind.sentence,
                            label: Text(s.textKindSentence),
                          ),
                        ],
                        selected: {_kind},
                        onSelectionChanged: (v) =>
                            setState(() => _kind = v.first),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _language,
                        decoration: InputDecoration(
                          labelText: s.language,
                          helperText: s.languageHelp,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      s.presetDictionaries,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.presetDictionariesHelp,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                sliver: SliverReorderableList(
                  itemCount: _order.length,
                  onReorderItem: (from, to) =>
                      setState(() => _order.insert(to, _order.removeAt(from))),
                  itemBuilder: (context, i) {
                    final id = _order[i];
                    final d = library.dictionary(id);
                    return Material(
                      key: ValueKey(id),
                      color: Colors.transparent,
                      child: CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _chosen.contains(id),
                        onChanged: (on) => setState(
                          () =>
                              on == true ? _chosen.add(id) : _chosen.remove(id),
                        ),
                        title: Text(d?.name ?? id),
                        subtitle: d == null || d.enabled
                            ? null
                            : Text(s.disabled),
                        secondary: ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_handle),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
