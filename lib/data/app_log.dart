// Lightweight rolling diagnostic log written to `<AppSupport>/dictbund.log`.
// Records lifecycle milestones, network/sync timings, UI slow frames (>300ms),
// and uncaught errors for debugging. Never logs tokens, API keys, or secrets.

import "dart:async";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:path/path.dart" as p;

class AppLog {
  AppLog._();
  static final instance = AppLog._();

  static const int maxBytes = 256 * 1024;
  static const int slowFrameThresholdMs = 300;

  File? _file;
  Future<void> _queue = Future<void>.value();
  bool _hooksInstalled = false;
  DateTime _lastSlowFrameLog = DateTime.fromMillisecondsSinceEpoch(0);

  File? get file => _file;

  /// Initializes file logging inside [directory] and installs global Flutter
  /// error + slow-frame (>300ms) listeners.
  Future<void> initialize(Directory directory) async {
    _file = File(p.join(directory.path, "dictbund.log"));
    await _rotateIfNeeded();
    if (!_hooksInstalled) {
      _hooksInstalled = true;
      final prevFlutterError = FlutterError.onError;
      FlutterError.onError = (details) {
        error("flutter", details.exceptionAsString(), null, details.stack);
        prevFlutterError?.call(details);
      };
      final prevPlatformError = PlatformDispatcher.instance.onError;
      PlatformDispatcher.instance.onError = (err, stack) {
        error("platform", "Uncaught async error", err, stack);
        return prevPlatformError?.call(err, stack) ?? false;
      };
      SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
    }
    info("app", "Started (${Platform.operatingSystem}, pid=$pid)");
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    var worstMs = 0;
    var worstBuildMs = 0;
    var worstRasterMs = 0;
    for (final t in timings) {
      final totalMs = t.totalSpan.inMilliseconds;
      if (totalMs > worstMs) {
        worstMs = totalMs;
        worstBuildMs = t.buildDuration.inMilliseconds;
        worstRasterMs = t.rasterDuration.inMilliseconds;
      }
    }
    if (worstMs < slowFrameThresholdMs) return;
    final now = DateTime.now();
    if (now.difference(_lastSlowFrameLog) < const Duration(seconds: 2)) return;
    _lastSlowFrameLog = now;
    warn(
      "ui",
      "Slow frame ${worstMs}ms (build=${worstBuildMs}ms, raster=${worstRasterMs}ms)",
    );
  }

  void info(String tag, String message) => _write("I", tag, message);

  void warn(String tag, String message) => _write("W", tag, message);

  void error(String tag, String message, [Object? err, StackTrace? stack]) {
    final buf = StringBuffer(message);
    if (err != null) buf.write(" | $err");
    if (stack != null) {
      final lines = stack
          .toString()
          .trim()
          .split("\n")
          .take(8)
          .map((l) => "  $l")
          .join("\n");
      if (lines.isNotEmpty) buf.write("\n$lines");
    }
    _write("E", tag, buf.toString());
  }

  void _write(String level, String tag, String message) {
    final target = _file;
    if (target == null) return;
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, "0");
    String three(int v) => v.toString().padLeft(3, "0");
    final ts =
        "${now.year}-${two(now.month)}-${two(now.day)} "
        "${two(now.hour)}:${two(now.minute)}:${two(now.second)}.${three(now.millisecond)}";
    final line = "$ts [$level][$tag] $message\n";
    _queue = _queue.then((_) async {
      try {
        await target.parent.create(recursive: true);
        await _rotateIfNeeded();
        await target.writeAsString(line, mode: FileMode.append, flush: true);
      } catch (_) {
        // Logging must never break app execution.
      }
    });
  }

  Future<void> _rotateIfNeeded() async {
    final target = _file;
    if (target == null) return;
    try {
      if (!await target.exists()) return;
      final len = await target.length();
      if (len < maxBytes) return;
      final backup = File("${target.path}.1");
      if (await backup.exists()) {
        await backup.delete();
      }
      await target.rename(backup.path);
    } catch (_) {}
  }

  /// Waits for pending log writes to flush (useful in tests).
  Future<void> flush() => _queue;
}
