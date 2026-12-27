// Lookup history view: browse recent or high-frequency words, filter, delete,
// or tap any item to look it up again.

import "dart:async";

import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/language_picker.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

enum _HistorySort { recent, frequent }

Future<String?> openHistoryPage(BuildContext context, {bool pickWord = true}) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => HistoryPage(pickWord: pickWord)),
    );

class HistoryPage extends ConsumerStatefulWidget {
  final bool pickWord;

  const HistoryPage({super.key, this.pickWord = true});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  final _filter = TextEditingController();
  _HistorySort _sort = _HistorySort.recent;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _confirmClear(Strings s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.historyClearQuestion),
        content: Text(s.historyClearNote),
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
    await ref.read(historyProvider.notifier).change((h) => h.clear());
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, "0");
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return "${two(local.hour)}:${two(local.minute)}";
    }
    if (local.year == now.year) {
      return "${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}";
    }
    return "${local.year}-${two(local.month)}-${two(local.day)}";
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final history = ref.watch(historyProvider);
    final query = _filter.text.trim().toLowerCase();
    final ordered = _sort == _HistorySort.recent
        ? history.byRecent()
        : history.byFrequency();
    final items = query.isEmpty
        ? ordered
        : [
            for (final e in ordered)
              if (e.word.toLowerCase().contains(query) ||
                  e.forms.any((f) => f.toLowerCase().contains(query)))
                e,
          ];

    return Scaffold(
      appBar: AppBar(
        title: Text(s.history),
        actions: [
          if (!history.isEmpty)
            TextButton(
              key: const ValueKey("historyClear"),
              onPressed: () => unawaited(_confirmClear(s)),
              child: Text(s.historyClear),
            ),
        ],
      ),
      body: history.isEmpty
          ? EmptyState(
              title: s.historyEmptyTitle,
              message: s.historyEmptyMessage,
            )
          : Column(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey("historyFilter"),
                              controller: _filter,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: s.historySearchHint,
                                isDense: true,
                                prefixIcon: const Icon(Icons.search, size: 19),
                                suffixIcon: _filter.text.isEmpty
                                    ? null
                                    : IconButton(
                                        icon: const Icon(Icons.close, size: 18),
                                        onPressed: () {
                                          _filter.clear();
                                          setState(() {});
                                        },
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SegmentedButton<_HistorySort>(
                            showSelectedIcon: false,
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: [
                              ButtonSegment(
                                value: _HistorySort.recent,
                                label: Text(s.historySortRecent),
                              ),
                              ButtonSegment(
                                value: _HistorySort.frequent,
                                label: Text(s.historySortFrequent),
                              ),
                            ],
                            selected: {_sort},
                            onSelectionChanged: (v) =>
                                setState(() => _sort = v.first),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      final meta = [
                        if (entry.language.isNotEmpty)
                          languageLabel(context, entry.language),
                        _formatDate(entry.lastSeen),
                        if (entry.forms.isNotEmpty) entry.forms.join(", "),
                      ].join(" · ");
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: Column(
                            children: [
                              if (index > 0)
                                const Divider(
                                  indent: 12,
                                  endIndent: 12,
                                  height: 1,
                                ),
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 2,
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        entry.word,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: entry.count >= 2
                                            ? palette.accentSoft
                                            : palette.raised,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        "×${entry.count}",
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: entry.count >= 2
                                              ? palette.accent
                                              : palette.inkSoft,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: meta.isEmpty
                                    ? null
                                    : Text(
                                        meta,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                trailing: IconButton(
                                  tooltip: s.delete,
                                  icon: Icon(
                                    Icons.close,
                                    size: 18,
                                    color: palette.inkSoft,
                                  ),
                                  onPressed: () => unawaited(
                                    ref
                                        .read(historyProvider.notifier)
                                        .change((h) => h.remove(entry.key)),
                                  ),
                                ),
                                onTap: widget.pickWord
                                    ? () =>
                                          Navigator.of(context).pop(entry.word)
                                    : null,
                              ),
                            ],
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
