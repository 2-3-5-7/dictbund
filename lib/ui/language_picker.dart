import "package:dictbund/ui/strings.dart";
import "package:material_ui/material_ui.dart";

const _names = {
  "de": ("德语", "German"),
  "en": ("英语", "English"),
  "fr": ("法语", "French"),
  "es": ("西班牙语", "Spanish"),
  "it": ("意大利语", "Italian"),
  "pt": ("葡萄牙语", "Portuguese"),
  "nl": ("荷兰语", "Dutch"),
  "ru": ("俄语", "Russian"),
  "ja": ("日语", "Japanese"),
  "ko": ("韩语", "Korean"),
  "zh": ("中文", "Chinese"),
};

String languageLabel(BuildContext context, String code) {
  final chinese = Localizations.localeOf(context).languageCode == "zh";
  if (code.isEmpty) return chinese ? "所有语言" : "All languages";
  final labels = _names[code];
  if (labels == null) return code;
  return chinese ? labels.$1 : labels.$2;
}

class LanguagePicker extends StatelessWidget {
  final String code;
  final ValueChanged<String> onChanged;
  const LanguagePicker({
    super.key,
    required this.code,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final codes = {"", ..._names.keys, code};
    return DropdownButtonFormField<String>(
      initialValue: code,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: s.language,
        helperText: s.languageHelp,
      ),
      items: [
        for (final item in codes)
          DropdownMenuItem(
            value: item,
            child: Text(languageLabel(context, item)),
          ),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}
