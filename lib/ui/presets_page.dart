import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/language_picker.dart";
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
              heroTag: "newPreset",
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
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  header: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                    child: Text(
                      s.priorityHint,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: palette.inkSoft),
                    ),
                  ),
                  itemCount: library.presets.length,
                  onReorderItem: (from, to) => unawaited(
                    ref
                        .read(libraryProvider.notifier)
                        .change((l) => l.movePreset(from, to)),
                  ),
                  itemBuilder: (context, i) {
                    final preset = library.presets[i];
                    return _PresetTile(
                      key: ValueKey(preset.id),
                      preset: preset,
                      i: i,
                      onEdit: () => unawaited(_open(context, preset)),
                    );
                  },
                ),
              ),
            ),
    );
  }
}

class _PresetTile extends ConsumerWidget {
  final Preset preset;
  final int i;
  final VoidCallback onEdit;
  const _PresetTile({
    super.key,
    required this.preset,
    required this.i,
    required this.onEdit,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final rule = preset.rule;
    final parts = [
      languageLabel(context, rule.language),
      rule.kind.label(s),
      rule.device.label(s),
      s.dictionaryCount(preset.dictionaryIds.length),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: i,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    Text("${i + 1}"),
                    const Icon(Icons.drag_handle, size: 19),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preset.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontSize: 17,
                              fontWeight: FontWeight.w400,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        parts.join(" · "),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: palette.inkSoft, height: 1.5),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: s.copyPreset,
              icon: const Icon(Icons.copy_outlined, size: 20),
              onPressed: () => unawaited(
                ref
                    .read(libraryProvider.notifier)
                    .change((l) => l.duplicatePreset(preset, s.copySuffix)),
              ),
            ),
            Semantics(
              label: "${s.enabledPreset} ${preset.name}",
              child: Switch(
                value: preset.enabled,
                onChanged: (value) => unawaited(
                  ref
                      .read(libraryProvider.notifier)
                      .change(
                        (l) => l.updatePreset(preset.copyWith(enabled: value)),
                      ),
                ),
              ),
            ),
          ],
        ),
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
  late String _language = widget.existing?.rule.language ?? "";
  late bool _enabled = widget.existing?.enabled ?? true;
  late PresetDevice _device = widget.existing?.rule.device ?? PresetDevice.any;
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
      enabled: _enabled,
      rule: PresetRule(device: _device, kind: _kind, language: _language),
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
                      title: Text(s.enabledPreset),
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v),
                    ),
                    const SizedBox(height: 12),
                    LanguagePicker(
                      code: _language,
                      onChanged: (v) => setState(() => _language = v),
                    ),
                    const SizedBox(height: 18),
                    Text(s.inputKind, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    SegmentedButton<PresetTextKind>(
                      showSelectedIcon: false,
                      segments: [
                        for (final kind in PresetTextKind.values)
                          ButtonSegment(
                            value: kind,
                            label: Text(kind.label(s)),
                          ),
                      ],
                      selected: {_kind},
                      onSelectionChanged: (v) =>
                          setState(() => _kind = v.first),
                    ),
                    const SizedBox(height: 18),
                    Text(s.device, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    SegmentedButton<PresetDevice>(
                      showSelectedIcon: false,
                      segments: [
                        for (final device in PresetDevice.values)
                          ButtonSegment(
                            value: device,
                            label: Text(device.label(s)),
                          ),
                      ],
                      selected: {_device},
                      onSelectionChanged: (v) =>
                          setState(() => _device = v.first),
                    ),
                    const SizedBox(height: 24),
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
