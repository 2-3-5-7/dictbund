import "package:dictbund/api/ai_client.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/mdx/mdx_files.dart";
import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/strings.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

class ApiFields extends StatelessWidget {
  const ApiFields({super.key, required this.value, required this.onChanged});
  final WebDictionaryApi value;
  final ValueChanged<WebDictionaryApi> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: value.provider,
          decoration: InputDecoration(labelText: s.service),
          isExpanded: true,
          items: [
            DropdownMenuItem(value: "", child: Text(s.defaultService)),
            for (final item in AiService.values)
              DropdownMenuItem(value: item.name, child: Text(item.label)),
            if (value.provider.isNotEmpty &&
                !AiService.values.any((v) => v.name == value.provider))
              DropdownMenuItem(
                value: value.provider,
                child: Text(value.provider),
              ),
          ],
          onChanged: (v) => onChanged(value.copyWith(provider: v)),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: Text(s.apiSettings),
            onPressed: () => openApiSettings(context, value.provider),
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          initialValue: value.model,
          decoration: InputDecoration(labelText: s.modelOptional),
          onChanged: (v) => onChanged(value.copyWith(model: v)),
        ),
        const SizedBox(height: 20),
        TextFormField(
          initialValue: value.prompt,
          minLines: 2,
          maxLines: 8,
          key: const ValueKey("apiPrompt"),
          decoration: InputDecoration(
            labelText: s.prompt,
            helperText: s.promptHelp,
            helperMaxLines: 3,
          ),
          onChanged: (v) => onChanged(value.copyWith(prompt: v)),
        ),
        const SizedBox(height: 20),
        TextFormField(
          initialValue: value.translationPrompt,
          minLines: 2,
          maxLines: 8,
          decoration: InputDecoration(
            labelText: s.sentencePrompt,
            helperText: s.sentencePromptHelp,
            helperMaxLines: 3,
          ),
          onChanged: (v) => onChanged(value.copyWith(translationPrompt: v)),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: !value.manual,
          title: Text(s.apiAuto),
          subtitle: Text(s.apiCost),
          onChanged: (v) => onChanged(value.copyWith(manual: !v)),
        ),
      ],
    );
  }
}

class MdxFields extends StatelessWidget {
  const MdxFields({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onError,
  });
  final MdxFiles? value;
  final ValueChanged<MdxFiles> onChanged;
  final ValueChanged<String> onError;

  Future<void> _pick(Strings s, {bool resources = false}) async {
    try {
      final files = await MdxImporter.pick(resources: resources);
      if (files.isEmpty) return;
      final mdx = files.where(
        (f) => p.extension(f.path).toLowerCase() == ".mdx",
      );
      final mdd = files.where(
        (f) => p.extension(f.path).toLowerCase() == ".mdd",
      );
      if (mdx.length != (resources ? 0 : 1) ||
          mdx.length + mdd.length != files.length) {
        onError(s.mdxPick);
        return;
      }
      onChanged(
        MdxFiles(
          resources ? value!.path : mdx.single.path,
          {
            if (resources) ...value!.resources,
            for (final f in mdd) f.path,
          }.toList(),
        ),
      );
    } catch (_) {
      onError(s.mdxInvalid);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final selected = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.mdxHint),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => _pick(s),
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(s.chooseMdx),
        ),
        if (selected != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(p.basename(selected.path)),
          ),
          for (final file in selected.resources)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.basename(file)),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: s.delete,
                onPressed: () => onChanged(
                  MdxFiles(
                    selected.path,
                    selected.resources.where((x) => x != file).toList(),
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: () => _pick(s, resources: true),
            child: Text(s.chooseMdd),
          ),
        ],
      ],
    );
  }
}
