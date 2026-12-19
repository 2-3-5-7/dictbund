// The four pages and how to move between them: a bottom bar on phones, a
// rail on the left on wider screens, always with words under the icons.

import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/dictionaries_page.dart";
import "package:dictbund/ui/lookup_page.dart";
import "package:dictbund/ui/presets_page.dart";
import "package:dictbund/ui/settings_page.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

/// Screens at least this wide get the rail instead of the bottom bar.
const wideLayoutWidth = 720.0;

class Shell extends ConsumerWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = Strings.of(context);
    final index = ref.watch(pageIndexProvider);
    void go(int i) => ref.read(pageIndexProvider.notifier).set(i);
    final destinations = [
      (Icons.search_outlined, Icons.search, s.lookup),
      (Icons.menu_book_outlined, Icons.menu_book, s.dictionaries),
      (Icons.layers_outlined, Icons.layers, s.presets),
      (Icons.settings_outlined, Icons.settings, s.settings),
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
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: index,
                onDestinationSelected: go,
                leading: const _RailTitle(),
                destinations: [
                  for (final (icon, selected, label) in destinations)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selected),
                      label: Text(label),
                    ),
                ],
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: go,
        destinations: [
          for (final (icon, selected, label) in destinations)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}

class _RailTitle extends StatelessWidget {
  const _RailTitle();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 20),
      child: Column(
        children: [
          const Ornament(size: 28),
          const SizedBox(height: 8),
          Text(
            "DictBund",
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: headingFonts.first,
              fontFamilyFallback: headingFonts.skip(1).toList(),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
