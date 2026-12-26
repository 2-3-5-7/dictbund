import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/ui/strings.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

Future<void> openApiSettings(BuildContext context, [String id = ""]) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApiSettings(initial: AiService.find(id)),
      ),
    );

class ApiSettings extends ConsumerStatefulWidget {
  const ApiSettings({super.key, this.initial});
  final AiService? initial;
  @override
  ConsumerState<ApiSettings> createState() => _ApiSettingsState();
}

class _ApiSettingsState extends ConsumerState<ApiSettings> {
  final url = TextEditingController(),
      model = TextEditingController(),
      token = TextEditingController();
  late AiService service;
  bool wasPrimary = false, busy = true, primary = false, saved = false;
  String? error;
  String? savedUrl;

  @override
  void initState() {
    super.initState();
    unawaited(_load(widget.initial));
  }

  @override
  void dispose() {
    url.dispose();
    model.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> _load(AiService? selected) async {
    final store = ref.read(aiProfilesProvider);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final main = await store.defaultService();
      final target = selected ?? main;
      final data = await store.read(target);
      if (!mounted) return;
      service = target;
      saved = data != null;
      primary = wasPrimary = main == target;
      savedUrl = data?.endpoint;
      url.text = savedUrl ?? target.endpoint;
      model.text = data?.model ?? "";
      token.text = data?.key ?? "";
      setState(() => busy = false);
    } catch (_) {
      if (mounted) setState(() => error = Strings.of(context).apiStorage);
    }
  }

  Future<void> _save({bool remove = false}) async {
    final s = Strings.of(context);
    final profile = AiProfile(
      url.text.trim(),
      model.text.trim(),
      token.text.trim(),
    );
    if (remove) {
      if (await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(s.apiReset),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(s.cancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(s.delete),
                    ),
                  ],
                ),
              ) !=
              true ||
          !mounted) {
        return;
      }
    } else if (!AiProfile.validEndpoint(profile.endpoint) ||
        profile.model.isEmpty ||
        (profile.key.isEmpty &&
            service != AiService.ollama &&
            service != AiService.custom)) {
      setState(() => error = s.apiCheck);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(aiProfilesProvider)
          .save(service, remove ? null : profile, makeDefault: primary);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = s.apiStorage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.apiSettings)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: busy
              ? Center(
                  child: error == null
                      ? const CircularProgressIndicator()
                      : Text(error!),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    DropdownButtonFormField<AiService>(
                      initialValue: service,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: s.service),
                      items: [
                        for (final v in AiService.values)
                          DropdownMenuItem(value: v, child: Text(v.label)),
                      ],
                      onChanged: (v) {
                        if (v != null && v != service) unawaited(_load(v));
                      },
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: s.apiUrl,
                        helperText: s.endpointHelp,
                        helperMaxLines: 3,
                      ),
                      onChanged: (value) {
                        if (savedUrl != null && value.trim() != savedUrl) {
                          token.clear();
                          savedUrl = null;
                        }
                      },
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: model,
                      autocorrect: false,
                      decoration: InputDecoration(labelText: s.apiModel),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: token,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: s.apiKey,
                        helperText: s.keyHint,
                        helperMaxLines: 3,
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: primary,
                      title: Text(s.setDefault),
                      onChanged: wasPrimary
                          ? null
                          : (v) => setState(() => primary = v!),
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => _save(), child: Text(s.save)),
                    if (saved)
                      TextButton(
                        onPressed: () => _save(remove: true),
                        child: Text(s.delete),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
