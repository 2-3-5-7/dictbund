import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/entry_actions.dart";
import "package:dictbund/ui/language_picker.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/sync_page.dart";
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
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    return Scaffold(
      appBar: wide ? null : AppBar(title: Text(s.presets)),
      floatingActionButton: wide || library.presets.isEmpty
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
                    key: const ValueKey("presetsOpenSync"),
                    onPressed: () => unawaited(openSyncPage(context)),
                    child: Text(s.importFromSync),
                  ),
                OutlinedButton(
                  onPressed: () => unawaited(_open(context)),
                  child: Text(s.newPreset),
                ),
              ],
            )
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: EdgeInsets.fromLTRB(
                wide ? 24 : 12,
                wide ? 16 : 8,
                wide ? 24 : 12,
                wide ? 24 : 96,
              ),
              header: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            dragsByLongPress
                                ? s.priorityHintTouch
                                : s.priorityHint,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.inkSoft),
                          ),
                        ),
                        if (wide) ...[
                          const SizedBox(width: 12),
                          FilledButton.icon(
                            key: const ValueKey("newPreset"),
                            onPressed: () => unawaited(_open(context)),
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(s.newPreset),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              itemCount: library.presets.length,
              onReorderItem: (from, to) => unawaited(
                ref
                    .read(libraryProvider.notifier)
                    .change((l) => l.movePreset(from, to)),
              ),
              proxyDecorator: (child, index, animation) {
                final preset = library.presets[index];
                return Material(
                  color: Colors.transparent,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _PresetTile(
                          preset: preset,
                          dragging: true,
                          onEdit: () {},
                        ),
                      ),
                    ),
                  ),
                );
              },
              itemBuilder: (context, i) {
                final preset = library.presets[i];
                return Center(
                  key: ValueKey(preset.id),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: DragToReorder(
                        index: i,
                        child: _PresetTile(
                          preset: preset,
                          onEdit: () => unawaited(_open(context, preset)),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _PresetTile extends ConsumerWidget {
  final Preset preset;
  final bool dragging;
  final VoidCallback onEdit;
  const _PresetTile({
    required this.preset,
    this.dragging = false,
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
      elevation: dragging ? 4 : 0,
      shadowColor: palette.ink.withValues(alpha: 0.18),
      shape: dragging
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: palette.inkSoft.withValues(alpha: 0.35)),
            )
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.name,
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w400),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      parts.join(" · "),
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: palette.inkSoft),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                label: "${s.enabledPreset} ${preset.name}",
                child: AppSwitch(
                  value: preset.enabled,
                  onChanged: (value) => unawaited(
                    ref
                        .read(libraryProvider.notifier)
                        .change(
                          (l) =>
                              l.updatePreset(preset.copyWith(enabled: value)),
                        ),
                  ),
                ),
              ),
            ],
          ),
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
  late final _libraryNotifier = ref.read(libraryProvider.notifier);
  late final _name = TextEditingController(text: widget.existing?.name);
  late String _language = widget.existing?.rule.language ?? "";
  late bool _enabled = widget.existing?.enabled ?? true;
  late PresetDevice _device = widget.existing?.rule.device ?? PresetDevice.any;
  late PresetTextKind _kind = widget.existing?.rule.kind ?? PresetTextKind.word;

  /// Every dictionary: the chosen ones first, in the preset's order.
  late final List<String> _order;
  late final Set<String> _chosen = {...?widget.existing?.dictionaryIds};
  String? _savedId;
  bool _dirty = false;
  bool _deleted = false;
  Timer? _saveTimer;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _savedId = widget.existing?.id;
    final all = ref.read(libraryProvider).dictionaries.map((d) => d.id);
    _order = [
      for (final id in widget.existing?.dictionaryIds ?? const <String>[])
        if (all.contains(id)) id,
      for (final id in all)
        if (!_chosen.contains(id)) id,
    ];
    _name.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_dirty && !_deleted) {
      _flushOnDispose();
    }
    _name.removeListener(_onNameChanged);
    _name.dispose();
    super.dispose();
  }

  Preset? _buildPreset() {
    final name = _name.text.trim();
    if (name.isEmpty) return null;
    final id = _savedId ?? newId();
    return Preset(
      id: id,
      name: name,
      dictionaryIds: [
        for (final id in _order)
          if (_chosen.contains(id)) id,
      ],
      enabled: _enabled,
      rule: PresetRule(device: _device, kind: _kind, language: _language),
    );
  }

  void _onNameChanged() {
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

  Future<void> _commitSave() async {
    if (_deleted || !_dirty) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      if (mounted && _savedId != null) {
        setState(() => _nameError = Strings.of(context).nameMissing);
      }
      return;
    }
    if (mounted && _nameError != null) {
      setState(() => _nameError = null);
    }
    final isNew = _savedId == null;
    final preset = _buildPreset();
    if (preset == null) return;
    _savedId = preset.id;
    _dirty = false;
    if (mounted && isNew) setState(() {});
    await _libraryNotifier.change(
      (l) => isNew ? l.addPreset(preset) : l.updatePreset(preset),
    );
  }

  void _flushOnDispose() {
    final isNew = _savedId == null;
    final preset = _buildPreset();
    if (preset == null) return;
    _savedId = preset.id;
    _dirty = false;
    unawaited(
      _libraryNotifier.change(
        (l) => isNew ? l.addPreset(preset) : l.updatePreset(preset),
      ),
    );
  }

  Future<void> _delete() async {
    final s = Strings.of(context);
    final id = _savedId;
    if (id == null) return;
    final displayName = _name.text.trim().isNotEmpty
        ? _name.text.trim()
        : (widget.existing?.name ?? "");
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.deletePresetQuestion(displayName)),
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
    await _libraryNotifier.change((l) => l.removePreset(id));
    if (mounted) Navigator.of(context).pop();
  }

  /// Opens a copy of this preset in place of this page.
  Future<void> _duplicate() async {
    final s = Strings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    _saveTimer?.cancel();
    await _commitSave();
    final savedId = _savedId;
    if (savedId == null || !mounted) return;
    final source = ref.read(libraryProvider).preset(savedId);
    if (source == null) return;
    final id = newId();
    await _libraryNotifier.change(
      (l) => l.duplicatePreset(source, id, s.copySuffix),
    );
    if (!mounted) return;
    final copy = ref.read(libraryProvider).preset(id);
    if (copy == null) return;
    messenger.showSnackBar(SnackBar(content: Text(s.duplicated)));
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => PresetForm(existing: copy)),
    );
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
          if (_savedId != null)
            EditorActions(
              onCopy: () => unawaited(_duplicate()),
              onDelete: () => unawaited(_delete()),
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: editorWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        onChanged: (v) {
                          setState(() => _enabled = v);
                          _saveNow();
                        },
                      ),
                      const SizedBox(height: 12),
                      LanguagePicker(
                        code: _language,
                        onChanged: (v) {
                          setState(() => _language = v);
                          _saveNow();
                        },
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
                        onSelectionChanged: (v) {
                          setState(() => _kind = v.first);
                          _saveNow();
                        },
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
                        onSelectionChanged: (v) {
                          setState(() => _device = v.first);
                          _saveNow();
                        },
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
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
            sliver: SliverReorderableList(
              itemCount: _order.length,
              onReorderItem: (from, to) {
                setState(() => _order.insert(to, _order.removeAt(from)));
                _saveNow();
              },
              proxyDecorator: (child, index, animation) {
                final id = _order[index];
                final d = library.dictionary(id);
                return Material(
                  color: Colors.transparent,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: editorWidth),
                      child: Material(
                        elevation: 3,
                        shadowColor: palette.ink.withValues(alpha: 0.16),
                        color: palette.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: palette.inkSoft.withValues(alpha: 0.30),
                          ),
                        ),
                        child: CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _chosen.contains(id),
                          onChanged: null,
                          title: d == null
                              ? Text(id)
                              : DictionaryTitle(name: d.name, label: d.label),
                          subtitle: d == null || d.enabled
                              ? null
                              : Text(s.disabled),
                          secondary: const Icon(Icons.drag_handle),
                        ),
                      ),
                    ),
                  ),
                );
              },
              itemBuilder: (context, i) {
                final id = _order[i];
                final d = library.dictionary(id);
                return Center(
                  key: ValueKey(id),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: editorWidth),
                    child: Material(
                      color: Colors.transparent,
                      child: CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _chosen.contains(id),
                        onChanged: (on) {
                          setState(
                            () => on == true
                                ? _chosen.add(id)
                                : _chosen.remove(id),
                          );
                          _saveNow();
                        },
                        title: d == null
                            ? Text(id)
                            : DictionaryTitle(name: d.name, label: d.label),
                        subtitle: d == null || d.enabled
                            ? null
                            : Text(s.disabled),
                        secondary: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: ReorderableDragStartListener(
                            index: i,
                            child: const Icon(Icons.drag_handle),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
