// Platform bridge for desktop global hotkeys, single-instance lookup IPC,
// and external lookup triggers (reusable by Android ACTION_PROCESS_TEXT later).

import "dart:async";
import "dart:io";

import "package:dictbund/data/settings.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

sealed class ExternalLookupEvent {
  const ExternalLookupEvent();
}

/// Brings LookupPage to focus and selects the search field for immediate typing,
/// or minimizes the window when already foregrounded with search focus.
class SummonLookupEvent extends ExternalLookupEvent {
  final bool inForeground;
  const SummonLookupEvent({this.inForeground = false});
}

/// Immediately looks up [text] in LookupPage.
class LookupTextEvent extends ExternalLookupEvent {
  final String text;
  const LookupTextEvent(this.text);
}

/// Win32 modifier flags matching `MOD_ALT`, `MOD_CONTROL`, `MOD_SHIFT`, `MOD_WIN`.
class HotkeyMods {
  static const int alt = 0x0001;
  static const int ctrl = 0x0002;
  static const int shift = 0x0004;
  static const int win = 0x0008;
}

class ParsedDesktopHotkey {
  final int modifiers;
  final int virtualKey;
  final String canonical;

  const ParsedDesktopHotkey({
    required this.modifiers,
    required this.virtualKey,
    required this.canonical,
  });
}

const _nameToVk = <String, int>{
  "F1": 0x70,
  "F2": 0x71,
  "F3": 0x72,
  "F4": 0x73,
  "F5": 0x74,
  "F6": 0x75,
  "F7": 0x76,
  "F8": 0x77,
  "F9": 0x78,
  "F10": 0x79,
  "F11": 0x7A,
  "F12": 0x7B,
  "SPACE": 0x20,
  "TAB": 0x09,
  "INSERT": 0x2D,
  "DELETE": 0x2E,
  "HOME": 0x24,
  "END": 0x23,
  "PAGEUP": 0x21,
  "PAGEDOWN": 0x22,
  "UP": 0x26,
  "DOWN": 0x28,
  "LEFT": 0x25,
  "RIGHT": 0x27,
  "`": 0xC0,
  "-": 0xBD,
  "=": 0xBB,
  "[": 0xDB,
  "]": 0xDD,
  "\\": 0xDC,
  ";": 0xBA,
  "'": 0xDE,
  ",": 0xBC,
  ".": 0xBE,
  "/": 0xBF,
};

const _canonicalKeyNames = <String, String>{
  "SPACE": "Space",
  "TAB": "Tab",
  "INSERT": "Insert",
  "DELETE": "Delete",
  "HOME": "Home",
  "END": "End",
  "PAGEUP": "PageUp",
  "PAGEDOWN": "PageDown",
  "UP": "Up",
  "DOWN": "Down",
  "LEFT": "Left",
  "RIGHT": "Right",
};

/// Parses a human-readable shortcut like `"Alt+F1"` or `"Ctrl+Alt+D"` into
/// Win32 modifier flags and virtual key code. Returns `null` if empty/invalid.
ParsedDesktopHotkey? parseDesktopHotkey(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final parts = trimmed
      .split("+")
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return null;

  var mods = 0;
  String? keyToken;
  for (final part in parts) {
    switch (part.toUpperCase()) {
      case "CTRL" || "CONTROL":
        mods |= HotkeyMods.ctrl;
      case "ALT":
        mods |= HotkeyMods.alt;
      case "SHIFT":
        mods |= HotkeyMods.shift;
      case "WIN" || "META" || "SUPER":
        mods |= HotkeyMods.win;
      default:
        if (keyToken != null) return null;
        keyToken = part;
    }
  }
  if (keyToken == null) return null;

  final upper = keyToken.toUpperCase();
  int? vk;
  String displayKey;
  if (upper.length == 1) {
    final code = upper.codeUnitAt(0);
    if ((code >= 0x41 && code <= 0x5A) || (code >= 0x30 && code <= 0x39)) {
      vk = code;
      displayKey = upper;
    } else {
      vk = _nameToVk[upper];
      displayKey = upper;
    }
  } else {
    vk = _nameToVk[upper];
    displayKey = _canonicalKeyNames[upper] ?? upper;
  }
  if (vk == null) return null;

  // Require at least one modifier unless it is a function key (F1..F12).
  final isFunctionKey = vk >= 0x70 && vk <= 0x7B;
  if (mods == 0 && !isFunctionKey) return null;

  final tokens = <String>[
    if ((mods & HotkeyMods.ctrl) != 0) "Ctrl",
    if ((mods & HotkeyMods.alt) != 0) "Alt",
    if ((mods & HotkeyMods.shift) != 0) "Shift",
    if ((mods & HotkeyMods.win) != 0) "Win",
    displayKey,
  ];
  return ParsedDesktopHotkey(
    modifiers: mods,
    virtualKey: vk,
    canonical: tokens.join("+"),
  );
}

/// Converts a Flutter [KeyDownEvent] into a canonical desktop hotkey string,
/// or `null` if the key is a bare modifier or unsupported key.
String? formatDesktopHotkeyFromEvent({
  required LogicalKeyboardKey logicalKey,
  required bool ctrl,
  required bool alt,
  required bool shift,
  required bool win,
}) {
  if (_isModifierKey(logicalKey)) return null;
  final keyName = _logicalKeyName(logicalKey);
  if (keyName == null) return null;
  final tokens = <String>[
    if (ctrl) "Ctrl",
    if (alt) "Alt",
    if (shift) "Shift",
    if (win) "Win",
    keyName,
  ];
  final parsed = parseDesktopHotkey(tokens.join("+"));
  return parsed?.canonical;
}

bool _isModifierKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.control ||
    key == LogicalKeyboardKey.controlLeft ||
    key == LogicalKeyboardKey.controlRight ||
    key == LogicalKeyboardKey.alt ||
    key == LogicalKeyboardKey.altLeft ||
    key == LogicalKeyboardKey.altRight ||
    key == LogicalKeyboardKey.shift ||
    key == LogicalKeyboardKey.shiftLeft ||
    key == LogicalKeyboardKey.shiftRight ||
    key == LogicalKeyboardKey.meta ||
    key == LogicalKeyboardKey.metaLeft ||
    key == LogicalKeyboardKey.metaRight;

String? _logicalKeyName(LogicalKeyboardKey key) {
  final fnKeys = {
    LogicalKeyboardKey.f1: "F1",
    LogicalKeyboardKey.f2: "F2",
    LogicalKeyboardKey.f3: "F3",
    LogicalKeyboardKey.f4: "F4",
    LogicalKeyboardKey.f5: "F5",
    LogicalKeyboardKey.f6: "F6",
    LogicalKeyboardKey.f7: "F7",
    LogicalKeyboardKey.f8: "F8",
    LogicalKeyboardKey.f9: "F9",
    LogicalKeyboardKey.f10: "F10",
    LogicalKeyboardKey.f11: "F11",
    LogicalKeyboardKey.f12: "F12",
    LogicalKeyboardKey.space: "Space",
    LogicalKeyboardKey.tab: "Tab",
    LogicalKeyboardKey.insert: "Insert",
    LogicalKeyboardKey.delete: "Delete",
    LogicalKeyboardKey.home: "Home",
    LogicalKeyboardKey.end: "End",
    LogicalKeyboardKey.pageUp: "PageUp",
    LogicalKeyboardKey.pageDown: "PageDown",
    LogicalKeyboardKey.arrowUp: "Up",
    LogicalKeyboardKey.arrowDown: "Down",
    LogicalKeyboardKey.arrowLeft: "Left",
    LogicalKeyboardKey.arrowRight: "Right",
    LogicalKeyboardKey.backquote: "`",
    LogicalKeyboardKey.minus: "-",
    LogicalKeyboardKey.equal: "=",
    LogicalKeyboardKey.bracketLeft: "[",
    LogicalKeyboardKey.bracketRight: "]",
    LogicalKeyboardKey.backslash: "\\",
    LogicalKeyboardKey.semicolon: ";",
    LogicalKeyboardKey.quoteSingle: "'",
    LogicalKeyboardKey.comma: ",",
    LogicalKeyboardKey.period: ".",
    LogicalKeyboardKey.slash: "/",
  };
  if (fnKeys[key] case final name?) return name;
  final label = key.keyLabel.trim().toUpperCase();
  if (label.length == 1) {
    final code = label.codeUnitAt(0);
    if ((code >= 0x41 && code <= 0x5A) || (code >= 0x30 && code <= 0x39)) {
      return label;
    }
  }
  return null;
}

/// Extracts `--lookup <text>` or `--lookup=<text>` from startup CLI arguments.
String? extractStartupLookupArg(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == "--lookup" && i + 1 < args.length) {
      final text = args[i + 1].trim();
      return text.isEmpty ? null : text;
    }
    const prefix = "--lookup=";
    if (arg.startsWith(prefix)) {
      final text = arg.substring(prefix.length).trim();
      return text.isEmpty ? null : text;
    }
  }
  return null;
}

class DesktopHotkeys {
  DesktopHotkeys._();
  static final instance = DesktopHotkeys._();

  static const _channel = MethodChannel("org.dictbund/desktop_hotkeys");

  final _controller = StreamController<ExternalLookupEvent>.broadcast();
  ExternalLookupEvent? _pending;
  bool _initialized = false;

  /// Optional test hook invoked when [minimize] is called.
  VoidCallback? onMinimizeForTest;

  Stream<ExternalLookupEvent> get events => _controller.stream;

  bool get _isWindows => !kIsWeb && Platform.isWindows;

  void initialize({String? initialLookup}) {
    if (initialLookup != null && initialLookup.trim().isNotEmpty) {
      dispatch(LookupTextEvent(initialLookup.trim()));
    }
    if (_initialized) return;
    _initialized = true;
    if (!_isWindows) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case "summon":
          dispatch(SummonLookupEvent(inForeground: call.arguments == true));
        case "lookup":
          final text = (call.arguments as String? ?? "").trim();
          if (text.isNotEmpty) dispatch(LookupTextEvent(text));
      }
    });
  }

  /// Dispatches an external lookup event (used by native channels and tests).
  void dispatch(ExternalLookupEvent event) {
    if (_controller.hasListener) {
      _controller.add(event);
    } else {
      _pending = event;
    }
  }

  /// Takes any event queued before a UI listener subscribed (e.g. cold-start CLI).
  ExternalLookupEvent? takePending() {
    final event = _pending;
    _pending = null;
    return event;
  }

  /// Applies [settings] to the Windows native hotkey manager.
  /// Returns `false` only if the configured summon hotkey conflicted with
  /// another application.
  Future<bool> apply(AppSettings settings) async {
    if (!_isWindows) return true;
    final parsed = parseDesktopHotkey(settings.summonHotkey);
    try {
      final ok = await _channel.invokeMethod<bool>("configure", {
        "summonModifiers": parsed?.modifiers ?? 0,
        "summonKey": parsed?.virtualKey ?? 0,
        "doubleCtrlC": settings.doubleCtrlCLookup,
        "altDoubleClick": settings.altDoubleClickLookup,
      });
      return ok ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  /// Moves Win32 native focus explicitly to the Flutter child view HWND
  /// (pulling focus back out of an embedded WebView2 if needed).
  Future<void> focusView() async {
    if (!_isWindows) return;
    try {
      await _channel.invokeMethod<bool>("focusView");
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  /// Minimizes the desktop window (used by smart Alt+F1 toggle).
  Future<void> minimize() async {
    if (onMinimizeForTest != null) {
      onMinimizeForTest!();
      return;
    }
    if (!_isWindows) return;
    try {
      await _channel.invokeMethod<bool>("minimize");
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  /// Temporarily suspends all global hotkeys while recording a new shortcut.
  Future<void> pause() async {
    if (!_isWindows) return;
    try {
      await _channel.invokeMethod<bool>("configure", const {
        "summonModifiers": 0,
        "summonKey": 0,
        "doubleCtrlC": false,
        "altDoubleClick": false,
      });
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }
}
