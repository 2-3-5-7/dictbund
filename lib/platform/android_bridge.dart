// Android platform bridge for ACTION_PROCESS_TEXT / ACTION_SEND half-screen
// popup lookups and zero-copy local MDX storage permission.

import "dart:io";

import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

class AndroidBridge {
  AndroidBridge._();
  static final instance = AndroidBridge._();

  static const _channel = MethodChannel("org.dictbund/android_bridge");

  bool _initialized = false;

  /// Optional test hooks.
  VoidCallback? onClosePopupForTest;
  ValueChanged<String>? onOpenFullAppForTest;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  Future<({bool popup, String text})> initialize() async {
    if (!_isAndroid) return (popup: false, text: "");
    if (!_initialized) {
      _initialized = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == "lookup") {
          final text = (call.arguments as String? ?? "").trim();
          if (text.isNotEmpty) {
            DesktopHotkeys.instance.dispatch(LookupTextEvent(text));
          }
        }
      });
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        "getInitialState",
      );
      final popup = raw?["popup"] == true;
      final text = (raw?["text"] as String? ?? "").trim();
      return (popup: popup, text: text);
    } on MissingPluginException {
      return (popup: false, text: "");
    } on PlatformException {
      return (popup: false, text: "");
    }
  }

  Future<void> closePopup() async {
    if (onClosePopupForTest != null) {
      onClosePopupForTest!();
      return;
    }
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>("closePopup");
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  Future<void> openFullApp(String word) async {
    if (onOpenFullAppForTest != null) {
      onOpenFullAppForTest!(word);
      return;
    }
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>("openFullApp", word.trim());
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  Future<String> getDeviceName() async {
    if (!_isAndroid) return "";
    try {
      return (await _channel.invokeMethod<String>("getDeviceName") ?? "")
          .trim();
    } on MissingPluginException {
      return "";
    } on PlatformException {
      return "";
    }
  }

  /// Whether the accessibility service that shows the book button beside a
  /// text selection is switched on.
  Future<bool> isSelectionLookupOn() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>("isSelectionLookupOn") ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens the system page where that service is switched on or off.
  Future<void> openAccessibilitySettings() =>
      _open("openAccessibilitySettings");

  /// Opens this app's system page, where Android lifts "restricted settings".
  Future<void> openAppInfo() => _open("openAppInfo");

  Future<void> _open(String method) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>(method);
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  /// Opens the system installer for a downloaded package.
  Future<bool> installPackage(String path) async =>
      await _channel.invokeMethod<bool>("installPackage", path) ?? false;

  Future<bool> hasStoragePermission() async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>("hasStoragePermission") ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> requestStoragePermission() async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>("requestStoragePermission") ??
          false;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }
}
