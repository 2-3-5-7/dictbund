// Android platform bridge for ACTION_PROCESS_TEXT / ACTION_SEND half-screen
// popup lookups and zero-copy local MDX storage permission.

import "dart:io";

import "package:dictbund/platform/desktop_hotkeys.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

/// An installed app, and whether the book button appears in it.
typedef SelectionApp = ({String package, String name, bool on});

/// Whether copied text is looked up, and whether adb has allowed that.
typedef CopyLookup = ({bool allowed, bool on});

class AndroidBridge {
  AndroidBridge._();
  static final instance = AndroidBridge._();

  static const _channel = MethodChannel("org.dictbund/android_bridge");

  bool _initialized = false;

  /// Optional test hooks.
  VoidCallback? onClosePopupForTest;
  ValueChanged<String>? onOpenFullAppForTest;
  List<SelectionApp>? selectionAppsForTest;
  CopyLookup? copyLookupForTest;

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

  /// The installed apps that can be opened, in no particular order.
  Future<List<SelectionApp>> selectionApps() async {
    if (selectionAppsForTest case final apps?) return [...apps];
    if (!_isAndroid) return [];
    try {
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>(
        "selectionApps",
      );
      return [
        for (final app in raw ?? const <Map<Object?, Object?>>[])
          (
            package: app["package"]! as String,
            name: app["name"]! as String,
            on: app["on"]! as bool,
          ),
      ];
    } on MissingPluginException {
      return [];
    } on PlatformException {
      return [];
    }
  }

  Future<void> setSelectionApp(String package, bool on) async {
    if (selectionAppsForTest case final apps?) {
      selectionAppsForTest = [
        for (final a in apps)
          a.package == package ? (package: package, name: a.name, on: on) : a,
      ];
      return;
    }
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>("setSelectionApp", {
      "package": package,
      "on": on,
    });
  }

  Future<CopyLookup> copyLookup() async {
    if (copyLookupForTest case final state?) return state;
    if (!_isAndroid) return (allowed: false, on: false);
    final raw = await _channel.invokeMapMethod<String, bool>("copyLookup");
    return (allowed: raw?["allowed"] ?? false, on: raw?["on"] ?? false);
  }

  Future<void> setCopyLookup(bool on) async {
    if (copyLookupForTest case final state?) {
      copyLookupForTest = (allowed: state.allowed, on: on);
      return;
    }
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>("setCopyLookup", on);
  }

  /// An installed app's icon as a PNG.
  Future<Uint8List?> appIcon(String package) async {
    if (!_isAndroid) return null;
    try {
      return await _channel.invokeMethod<Uint8List>("appIcon", package);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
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
