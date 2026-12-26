// The few quiet decorations: a small terracotta starburst and a thin
// muted-gold rule. Used only in empty states, page titles and the
// About page, never on lookup results or dictionary pages.

import "package:dictbund/ui/theme.dart";
import "package:material_ui/material_ui.dart";

class BookLogo extends StatelessWidget {
  const BookLogo({super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
    "assets/about.webp",
    width: 52,
    height: 52,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
    semanticLabel: "DictBund",
  );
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

/// A calm centred message with the starburst, for pages with nothing to show
/// yet. [actions] are the buttons that fill the page.
class EmptyState extends StatelessWidget {
  final String title;
  final String? message;
  final List<Widget> actions;
  final Widget? ornament;

  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.actions = const [],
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
            ],
          ),
        ),
      ),
    );
  }
}
