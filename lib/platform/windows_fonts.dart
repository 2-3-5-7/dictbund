// The fonts the Windows version asks for. None ship with the app, so on a
// fresh system it falls back to others; this tells which ones are missing.

import "dart:io";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

/// The font asked first, which decides how Latin letters look.
const latinFont = "Roboto";
const chineseFont = "Noto Sans CJK SC";

/// The same typeface under Adobe's name.
const _sourceHanSans = "Source Han Sans SC";

const _channel = MethodChannel("org.dictbund/desktop_hotkeys");

/// Those of [latinFont] and [chineseFont] that are not
/// installed. Always empty on other systems.
Future<List<String>> findMissingFonts() async {
  if (kIsWeb || !Platform.isWindows) return const [];
  try {
    final missing = await _channel.invokeListMethod<String>("missingFonts", [
      latinFont,
      chineseFont,
      _sourceHanSans,
    ]);
    if (missing == null) return const [];
    return [
      if (missing.contains(latinFont)) latinFont,
      if (missing.contains(chineseFont) && missing.contains(_sourceHanSans))
        chineseFont,
    ];
  } on MissingPluginException {
    return const [];
  } on PlatformException {
    return const [];
  }
}
