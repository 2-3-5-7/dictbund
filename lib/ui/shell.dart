// The four pages and how to move between them: a bottom bar on phones, a
// rail on the left on wider screens. Icons only; the names are there for
// screen readers.

import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/actions.dart";
import "package:dictbund/ui/dictionaries_page.dart";
import "package:dictbund/ui/lookup_page.dart";
import "package:dictbund/ui/presets_page.dart";
import "package:dictbund/ui/settings_page.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class Shell extends ConsumerWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final index = ref.watch(pageIndexProvider);
    // Said once per start; the settings page keeps showing it.
    ref.listen(missingFontsProvider, (before, now) {
      final fonts = now.value ?? const [];
      if (before?.value == null && fonts.isNotEmpty) {
        final lines = fonts.map(s.missingFont).join("\n");
        tell(context, "${s.missingFontsTitle}\n$lines");
      }
    });
    void go(int i) => ref.read(pageIndexProvider.notifier).set(i);
    final destinations = [
      (Icons.search_outlined, s.lookup),
      (Icons.menu_book_outlined, s.dictionaries),
      (Icons.layers_outlined, s.presets),
      (Icons.settings_outlined, s.settings),
    ];
    // Every page stays alive, so a lookup's pages are still loaded after
    // a visit to another page.
    final pages = IndexedStack(
      index: index,
      children: const [
        LookupPage(),
        DictionariesPage(),
        PresetsPage(),
        SettingsPage(),
      ],
    );
    final palette = Palette.of(context);
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const ValueKey("desktopRail"),
                width: 72,
                color: palette.surface,
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(7, 10, 7, 10),
                  child: Column(
                    children: [
                      for (final (i, (icon, label))
                          in destinations.indexed) ...[
                        if (i > 0) const SizedBox(height: 6),
                        _NavTile(
                          key: ValueKey("nav_$i"),
                          icon: icon,
                          label: label,
                          selected: i == index,
                          palette: palette,
                          width: 58,
                          height: 46,
                          iconSize: 24,
                          onTap: () => go(i),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: pages),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(bottom: false, child: pages),
      bottomNavigationBar: Theme(
        data: Theme.of(context).copyWith(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: NavigationBar(
          height: 62,
          selectedIndex: index,
          onDestinationSelected: go,
          indicatorColor: Colors.transparent,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
          destinations: [
            for (final (i, (icon, label)) in destinations.indexed)
              NavigationDestination(
                icon: _NavTile(
                  key: ValueKey("nav_$i"),
                  icon: icon,
                  label: label,
                  selected: false,
                  palette: palette,
                  width: 72,
                  height: 46,
                  iconSize: 25,
                ),
                selectedIcon: _NavTile(
                  key: ValueKey("nav_$i"),
                  icon: icon,
                  label: label,
                  selected: true,
                  palette: palette,
                  width: 72,
                  height: 46,
                  iconSize: 25,
                ),
                label: "",
                tooltip: "",
              ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Palette palette;
  final double width;
  final double height;
  final double iconSize;
  final VoidCallback? onTap;

  const _NavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.palette,
    required this.width,
    required this.height,
    required this.iconSize,
    this.onTap,
  });

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? p.raised
        : (_hovered ? p.raised.withValues(alpha: 0.55) : Colors.transparent);
    final fg = widget.selected ? p.ink : p.inkSoft;
    Widget tile = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        width: widget.width,
        height: widget.height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: widget.selected ? p.line : Colors.transparent,
            width: 1,
          ),
        ),
        child: Icon(widget.icon, size: widget.iconSize, color: fg),
      ),
    );
    if (widget.onTap != null) {
      tile = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: tile,
      );
    }
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: tile,
    );
  }
}
