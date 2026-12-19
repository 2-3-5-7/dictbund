// The few quiet decorations: the small radiating flower from the icon and
// a thin muted-gold rule. Used only in empty states, page titles and the
// About page, never on lookup results or dictionary pages.

import "dart:math";

import "package:dictbund/ui/theme.dart";
import "package:material_ui/material_ui.dart";

/// A small line-drawn flower: thin gold petals around a terracotta heart.
class Flower extends StatelessWidget {
  final double size;

  const Flower({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _FlowerPainter(palette)),
    );
  }
}

class _FlowerPainter extends CustomPainter {
  final Palette palette;

  _FlowerPainter(this.palette);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    const petals = 10;
    final stroke = Paint()
      ..color = palette.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1, radius / 28);
    final fill = Paint()..color = palette.gold.withValues(alpha: 0.10);
    for (var i = 0; i < petals; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(2 * pi * i / petals);
      final petal = Rect.fromLTWH(
        -radius * 0.13,
        -radius * 0.96,
        radius * 0.26,
        radius * 0.66,
      );
      canvas.drawOval(petal, fill);
      canvas.drawOval(petal, stroke);
      canvas.restore();
    }
    canvas.drawCircle(
      center,
      radius * 0.2,
      Paint()..color = palette.accent.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      center,
      radius * 0.2,
      Paint()
        ..color = palette.gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1, radius / 28),
    );
  }

  @override
  bool shouldRepaint(_FlowerPainter old) => old.palette != palette;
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

/// A calm centred message with the flower, for pages with nothing to show
/// yet. [actions] are the buttons that fill the page.
class EmptyState extends StatelessWidget {
  final String title;
  final String? message;
  final List<Widget> actions;
  final bool flower;

  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.actions = const [],
    this.flower = true,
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
              if (flower) ...[const Flower(), const SizedBox(height: 20)],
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
            ],
          ),
        ),
      ),
    );
  }
}
