import "dart:async";

import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/decor.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:material_ui/material_ui.dart";

const appVersion = "0.1.0";

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.smart_toy_outlined),
                  title: Text(s.apiSettings),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openApiSettings(context),
                ),
              ),
              heading(s.about),
              Card(
                child: ListTile(
                  key: const ValueKey("openAbout"),
                  leading: const Ornament(size: 28),
                  title: const Text("DictBund"),
                  subtitle: Text("${s.version} $appVersion"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AboutPage(),
                      ),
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

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final theme = Theme.of(context);
    final palette = Palette.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: palette.inkSoft,
      height: 1.6,
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.about)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                Image.asset("assets/about.webp", width: 220),
                const SizedBox(height: 16),
                Text("DictBund", style: theme.textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text(s.aboutTagline, style: quiet),
                const SizedBox(height: 16),
                const GoldRule(width: 140),
                const SizedBox(height: 16),
                Text("${s.version} $appVersion", style: quiet),
                const SizedBox(height: 4),
                Text(s.aboutInspiration, style: quiet),
                const SizedBox(height: 4),
                Text(s.aboutCiyue, style: quiet, textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text("MIT License", style: quiet),
                const SizedBox(height: 20),
                OutlinedButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: "DictBund",
                    applicationVersion: appVersion,
                  ),
                  child: Text(s.licenses),
                ),
                const SizedBox(height: 24),
                const Ornament(size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
