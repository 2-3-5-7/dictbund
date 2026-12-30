// The few quiet decorations: a small terracotta starburst and a thin
// muted-gold rule. Used only in empty states, page titles and the
// About page, never on lookup results or dictionary pages.

import "dart:io";

import "package:dictbund/ui/book_easter_egg.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

class BookLogo extends StatelessWidget {
  final double size;
  const BookLogo({super.key, this.size = 160});
  @override
  Widget build(BuildContext context) => InteractiveBookLogo(size: size);
}

/// The small terracotta starburst (assets/ornament.png), shown as it is.
class Ornament extends StatelessWidget {
  final double size;

  const Ornament({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) => Image.asset(
    "assets/ornament.png",
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

/// A thin gold rule that fades out at both ends.
class GoldRule extends StatelessWidget {
  final double width;

  const GoldRule({super.key, this.width = 96});

  @override
  Widget build(BuildContext context) {
    final gold = Palette.of(context).gold;
    return Container(
      width: width,
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [gold.withValues(alpha: 0), gold, gold.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// A quiet, crisp toggle switch without Material 3's thumb-bloating animation.
/// Uses compact desktop sizing and comfortable touch sizing on phones.
class AppSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const AppSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final desktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    final width = desktop ? 34.0 : 42.0;
    final height = desktop ? 20.0 : 24.0;
    final thumb = desktop ? 14.0 : 18.0;
    final enabled = onChanged != null;
    final activeTrack = const Color(0xFF9B897A);
    final trackColor = value ? activeTrack : palette.paper;
    final borderColor = value ? activeTrack : palette.line;
    final thumbColor = value
        ? palette.surface
        : palette.inkSoft.withValues(alpha: 0.50);

    return Semantics(
      toggled: value,
      enabled: enabled,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => onChanged!(!value) : null,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 4 : 6,
              vertical: desktop ? 6 : 8,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              width: width,
              height: height,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(height / 2),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 110),
                curve: Curves.easeOutCubic,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: thumb,
                  height: thumb,
                  decoration: BoxDecoration(
                    color: thumbColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An editorial section heading with an optional item count, a delicate fading
/// gold-tinted rule, and an optional trailing action.
class SectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          count == null ? title : "$title · $count",
          style: theme.textTheme.titleSmall?.copyWith(
            color: palette.inkSoft,
            letterSpacing: 0.4,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  palette.gold.withValues(alpha: 0.42),
                  palette.gold.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

/// Dictionary name with an optional quiet muted label beside it (e.g. `PONS  德英`).
class DictionaryTitle extends StatelessWidget {
  final String name;
  final String label;
  final TextStyle? style;
  final Color? labelColor;
  final double gap;

  const DictionaryTitle({
    super.key,
    required this.name,
    this.label = "",
    this.style,
    this.labelColor,
    this.gap = 8,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final nameText = Text(
      name,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (label.isEmpty) return nameText;
    final labelStyle = (style ?? Theme.of(context).textTheme.bodyMedium)
        ?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          letterSpacing: 0,
          color: labelColor ?? palette.inkSoft,
        );
    return Row(
      children: [
        Flexible(child: nameText),
        SizedBox(width: gap),
        Text(label, style: labelStyle, maxLines: 1),
      ],
    );
  }
}

/// The path of a local dictionary on one line. When it is too long the front
/// goes, as the file name says most; the pointer shows all of it.
class PathText extends StatelessWidget {
  final String path;

  /// Shown before the path and never cut.
  final String prefix;
  final TextStyle? style;

  const PathText(this.path, {super.key, this.prefix = "", this.style});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      );
      final font = DefaultTextStyle.of(context).style.merge(style);
      bool fits(String text) {
        painter.text = TextSpan(text: text, style: font);
        painter.layout();
        return painter.width <= bounds.maxWidth;
      }

      var shown = "$prefix$path";
      final cut = !fits(shown);
      if (cut) {
        // The longest end of the path that fits.
        final letters = path.characters;
        var low = 0;
        var high = letters.length;
        while (low < high) {
          final middle = (low + high + 1) ~/ 2;
          if (fits("$prefix…${letters.takeLast(middle)}")) {
            low = middle;
          } else {
            high = middle - 1;
          }
        }
        shown = "$prefix…${letters.takeLast(low)}";
      }
      painter.dispose();
      final text = Text(
        shown,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.clip,
        semanticsLabel: "$prefix$path",
      );
      if (!cut) return text;
      // A long press drags the row, so only the pointer opens this.
      return Tooltip(
        message: path,
        triggerMode: TooltipTriggerMode.manual,
        excludeFromSemantics: true,
        child: text,
      );
    },
  );
}

/// A calm centred message with the starburst, for pages with nothing to show
/// yet. [actions] are full-width buttons; [footer] holds lighter inline items
/// such as recent-lookup chips.
class EmptyState extends StatelessWidget {
  final String title;
  final String? message;
  final List<Widget> actions;
  final Widget? footer;
  final Widget? ornament;

  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.actions = const [],
    this.footer,
    this.ornament = const Ornament(),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ornament != null) ...[ornament!, const SizedBox(height: 20)],
              Text(
                title,
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const GoldRule(),
              if (message != null) ...[
                const SizedBox(height: 12),
                Text(
                  message!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.inkSoft,
                    height: 1.6,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 24),
                for (final action in actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(width: double.infinity, child: action),
                  ),
              ],
              if (footer != null) ...[const SizedBox(height: 20), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A book with a bookmark, drawn like the outlined Material icons around it.
class BookmarkedBookIcon extends StatelessWidget {
  const BookmarkedBookIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(theme.size ?? 24),
      painter: _BookmarkedBookPainter(theme.color ?? const Color(0xFF000000)),
    );
  }
}

class _BookmarkedBookPainter extends CustomPainter {
  final Color color;
  const _BookmarkedBookPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const corner = Radius.circular(2);
    // On a grid of 24 by 24, as Material icons are.
    final path = Path()
      ..moveTo(19, 17)
      ..lineTo(6.5, 17)
      ..arcToPoint(const Offset(6.5, 21), radius: corner, clockwise: false)
      ..lineTo(19, 21)
      ..lineTo(19, 3)
      ..lineTo(6.5, 3)
      ..arcToPoint(const Offset(4.5, 5), radius: corner, clockwise: false)
      ..lineTo(4.5, 19)
      ..moveTo(11, 3)
      ..lineTo(11, 10)
      ..lineTo(13, 8.4)
      ..lineTo(15, 10)
      ..lineTo(15, 3);
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BookmarkedBookPainter old) => old.color != color;
}
