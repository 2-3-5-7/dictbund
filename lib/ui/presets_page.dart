import "dart:async";

import "package:dictbund/data/library.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/entry_actions.dart";
import "package:dictbund/ui/language_picker.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/sync_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter/services.dart";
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

  final _search = TextEditingController();

  /// The preset's dictionaries, in its order.
  late final List<String> _chosen;

  /// How many at the front of [_chosen] were ticked since this page opened.
  /// The next one goes behind them, ahead of those chosen earlier.
  int _added = 0;
  String? _savedId;
  bool _dirty = false;
  bool _deleted = false;
  Timer? _saveTimer;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _savedId = widget.existing?.id;
    final library = ref.read(libraryProvider);
    _chosen = [
      for (final id in widget.existing?.dictionaryIds ?? const <String>[])
        if (library.dictionary(id) != null) id,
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
    _search.dispose();
    super.dispose();
  }

  Preset? _buildPreset() {
    final name = _name.text.trim();
    if (name.isEmpty) return null;
    final id = _savedId ?? newId();
    return Preset(
      id: id,
      name: name,
      dictionaryIds: [..._chosen],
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

  void _toggle(String id) {
    setState(() {
      final at = _chosen.indexOf(id);
      if (at < 0) {
        _chosen.insert(_added++, id);
      } else {
        _chosen.removeAt(at);
        if (at < _added) _added--;
      }
    });
    _saveNow();
  }

  void _moveChosen(int from, int to) {
    setState(() {
      _chosen.insert(to, _chosen.removeAt(from));
      if (from < _added && to >= _added) {
        _added--;
      } else if (from >= _added && to < _added) {
        _added++;
      }
    });
    _saveNow();
  }

  void _clearSearch() => setState(_search.clear);

  /// Why a dictionary is not shown in lookups here, or which file it is when
  /// another local one has the same name and label.
  String? _noteOf(DictionaryEntry d) {
    final s = Strings.of(context);
    if (!d.enabled) return s.disabled;
    if (d.kind != DictionaryKind.local) return null;
    if (isMissingHere(d, ref.watch(localFilesProvider))) return s.localMissing;
    final twin = ref
        .watch(libraryProvider)
        .dictionaries
        .any((o) => o.id != d.id && o.fullName == d.fullName && o.mdx != null);
    return twin ? d.mdx : null;
  }

  /// One dictionary row. All rows are equally high, so that a row that moves
  /// to the selected ones above does not shift what is on screen below it.
  /// [index] is its place among the selected ones, if it can be dragged.
  Widget _row(DictionaryEntry? d, {String id = "", int? index}) {
    final title = d == null
        ? Text(id, maxLines: 1)
        : DictionaryTitle(name: d.name, label: d.label);
    final note = d == null ? null : _noteOf(d);
    return Center(
      key: ValueKey(id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: editorWidth),
        child: Material(
          color: Colors.transparent,
          child: CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            value: _chosen.contains(id),
            onChanged: (_) => _toggle(id),
            title: note == null
                ? title
                : Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: PathText(
                          note,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
            secondary: index == null
                ? null
                : MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: ReorderableDragStartListener(
                      index: index,
                      child: const Icon(Icons.drag_handle),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// A row lifted by a drag.
  Widget _lifted(Widget child, int index, Animation<double> animation) {
    final palette = Palette.of(context);
    return Stack(
      children: [
        Positioned.fill(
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
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        Material(color: Colors.transparent, child: child),
      ],
    );
  }

  /// The selected dictionaries, then the rest in the order of the dictionary
  /// list. A search only hides rows. Dragging waits until it is cleared, as
  /// the places between hidden rows cannot be seen.
  List<Widget> _dictionarySlivers(Library library) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final note = theme.textTheme.bodySmall?.copyWith(color: palette.inkSoft);
    final words = _search.text.toLowerCase().split(RegExp(r"\s+"));
    final searching = words.any((word) => word.isNotEmpty);
    bool matches(DictionaryEntry? d) =>
        !searching ||
        d != null && words.every("${d.name} ${d.label}".toLowerCase().contains);
    final chosen = [
      for (final id in _chosen)
        if (matches(library.dictionary(id))) id,
    ];
    final others = [
      for (final d in library.listedDictionaries)
        if (!_chosen.contains(d.id) && matches(d)) d,
    ];
    const side = EdgeInsets.symmetric(horizontal: 12);
    final heading = others.isNotEmpty
        ? s.presetNotSelected
        : (searching && chosen.isEmpty ? s.presetNoMatch : null);
    return [
      SliverPadding(
        key: const ValueKey("presetSelected"),
        padding: side,
        sliver: SliverReorderableList(
          itemCount: chosen.length,
          prototypeItem: _row(null),
          onReorderItem: _moveChosen,
          proxyDecorator: _lifted,
          itemBuilder: (context, i) => _row(
            library.dictionary(chosen[i]),
            id: chosen[i],
            index: searching ? null : i,
          ),
        ),
      ),
      if (heading != null)
        SliverToBoxAdapter(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: editorWidth),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              alignment: Alignment.centerLeft,
              child: Text(heading, style: note),
            ),
          ),
        ),
      SliverPadding(
        key: const ValueKey("presetOthers"),
        padding: side.copyWith(bottom: 32),
        sliver: SliverPrototypeExtentList.builder(
          prototypeItem: _row(null),
          itemCount: others.length,
          itemBuilder: (context, i) => _row(others[i], id: others[i].id),
        ),
      ),
    ];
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
    return CallbackShortcuts(
      bindings: {
        if (_search.text.isNotEmpty)
          const SingleActivator(LogicalKeyboardKey.escape): _clearSearch,
      },
      // Keeps the focus below the shortcut after a click outside the field.
      child: FocusScope(
        child: Scaffold(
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
                          const SizedBox(height: 10),
                          TextField(
                            key: const ValueKey("presetSearch"),
                            controller: _search,
                            autocorrect: false,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: s.presetSearchHint,
                              isDense: true,
                              prefixIcon: const Icon(Icons.search, size: 19),
                              suffixIcon: _search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: _clearSearch,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ..._dictionarySlivers(library),
            ],
          ),
        ),
      ),
    );
  }
}
