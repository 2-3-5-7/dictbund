// What dictionaries and presets have in common: moving them in their lists,
// and the copy and delete buttons of their editors.

import "dart:math" as math;

import "package:dictbund/ui/strings.dart";
import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

/// Width of an editor's fields, which its buttons line up with.
const editorWidth = 640.0;

/// A finger scrolls the list, so there a long press starts moving an entry.
/// A mouse can drag it right away.
bool get dragsByLongPress =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Lets the whole of [child] be dragged to another place in a reorderable
/// list; a tap still reaches it.
class DragToReorder extends StatelessWidget {
  final int index;
  final Widget child;

  const DragToReorder({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) => dragsByLongPress
      ? ReorderableDelayedDragStartListener(index: index, child: child)
      : ReorderableDragStartListener(index: index, child: child);
}

/// Copy and delete at the end of an editor's app bar, above the right edge
/// of its fields however wide the window is.
class EditorActions extends StatelessWidget {
  /// Null leaves the copy button out.
  final VoidCallback? onCopy;
  final VoidCallback? onDelete;

  const EditorActions({super.key, this.onCopy, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final width = MediaQuery.sizeOf(context).width;
    const inset = 10.0;
    ButtonStyle style([Color? color]) => TextButton.styleFrom(
      foregroundColor: color,
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: inset),
    );
    final side = math.max(20.0, (width - editorWidth) / 2);
    return Padding(
      padding: EdgeInsets.only(right: side - inset),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onCopy != null)
            TextButton.icon(
              key: const ValueKey("editorCopy"),
              style: style(),
              onPressed: onCopy,
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: Text(s.duplicate),
            ),
          TextButton.icon(
            key: const ValueKey("editorDelete"),
            style: style(Theme.of(context).colorScheme.error),
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(s.delete),
          ),
        ],
      ),
    );
  }
}

/// Two columns of equal tiles that make room while one is dragged, like
/// [ReorderableListView] does for a single column.
class ReorderableTwoColumns extends StatefulWidget {
  /// Space after each tile. It belongs to the tile's cell, so the whole grid
  /// is [columnGap] wider and [rowGap] taller than what is seen of it.
  static const columnGap = 12.0;
  static const rowGap = 10.0;

  final List<String> ids;
  final double width;
  final IndexedWidgetBuilder itemBuilder;
  final void Function(int from, int to) onReorder;

  const ReorderableTwoColumns({
    super.key,
    required this.ids,
    required this.width,
    required this.itemBuilder,
    required this.onReorder,
  });

  @override
  State<ReorderableTwoColumns> createState() => _ReorderableTwoColumnsState();
}

class _ReorderableTwoColumnsState extends State<ReorderableTwoColumns> {
  EdgeDraggingAutoScroller? _scroller;
  bool _dragging = false;
  Offset _pointer = Offset.zero;

  /// The tile being moved and the place it would take. Kept after the drop
  /// until the new order arrives.
  int? _from;
  int? _to;

  @override
  void didUpdateWidget(ReorderableTwoColumns old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.ids, widget.ids)) _from = _to = null;
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    super.dispose();
  }

  void _start(int index) {
    _scroller = EdgeDraggingAutoScroller(
      Scrollable.of(context),
      onScrollViewScrolled: _follow,
      velocityScalar: 20,
    );
    setState(() {
      _dragging = true;
      _from = _to = index;
    });
  }

  void _update(DragUpdateDetails details) {
    _pointer = details.globalPosition;
    _follow();
  }

  /// Makes room at the place under the pointer.
  void _follow() {
    if (!mounted || !_dragging || _from == null) return;
    final box = context.findRenderObject()! as RenderBox;
    final at = box.globalToLocal(_pointer);
    final rows = (widget.ids.length + 1) ~/ 2;
    final row = (at.dy / box.size.height * rows).floor().clamp(0, rows - 1);
    final column = at.dx < box.size.width / 2 ? 0 : 1;
    final to = math.min(row * 2 + column, widget.ids.length - 1);
    if (to != _to) setState(() => _to = to);
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromCenter(center: _pointer, width: 1, height: 80),
    );
  }

  void _end() {
    _scroller?.stopAutoScroll();
    if (!mounted) return;
    final from = _from;
    final to = _to;
    setState(() => _dragging = false);
    if (from != null && to != null && from != to) widget.onReorder(from, to);
  }

  /// Where the tile [i] goes while another is moved.
  int _place(int i) {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return i;
    if (i == from) return to;
    if (i > from && i <= to) return i - 1;
    if (i < from && i >= to) return i + 1;
    return i;
  }

  Widget _cell(BuildContext context, int i, double width) {
    final place = _place(i);
    final tile = SizedBox(
      width: width - ReorderableTwoColumns.columnGap,
      child: widget.itemBuilder(context, i),
    );
    final feedback = Material(
      elevation: 6,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: tile,
    );
    final gap = Opacity(opacity: 0, child: tile);
    return AnimatedSlide(
      key: ValueKey(widget.ids[i]),
      // Whole cells, so the distance needs no measuring.
      offset: Offset(
        (place % 2 - i % 2).toDouble(),
        (place ~/ 2 - i ~/ 2).toDouble(),
      ),
      duration: _dragging ? const Duration(milliseconds: 200) : Duration.zero,
      curve: Curves.easeOut,
      child: Padding(
        padding: const EdgeInsets.only(
          right: ReorderableTwoColumns.columnGap,
          bottom: ReorderableTwoColumns.rowGap,
        ),
        child: dragsByLongPress
            ? LongPressDraggable<int>(
                maxSimultaneousDrags: 1,
                feedback: feedback,
                childWhenDragging: gap,
                onDragStarted: () => _start(i),
                onDragUpdate: _update,
                onDragEnd: (_) => _end(),
                child: tile,
              )
            : Draggable<int>(
                maxSimultaneousDrags: 1,
                feedback: feedback,
                childWhenDragging: gap,
                onDragStarted: () => _start(i),
                onDragUpdate: _update,
                onDragEnd: (_) => _end(),
                child: tile,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A hair less than half, so rounding never puts a pair on two lines.
    final width = (widget.width + ReorderableTwoColumns.columnGap) / 2 - 0.01;
    return Wrap(
      children: [
        for (var i = 0; i < widget.ids.length; i++) _cell(context, i, width),
      ],
    );
  }
}
