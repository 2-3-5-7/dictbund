// Where new versions of the app come from: the build workflow puts the
// newest packages and update.json into one GitHub release, always at the
// same address, which can be read without signing in.

import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:ui";

import "package:crypto/crypto.dart";
import "package:dictbund/platform/android_bridge.dart";
import "package:flutter/services.dart";
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";

const _releases = "https://github.com/2-3-5-7/dictbund/releases";
const _files = "$_releases/download/latest-build";
const updatePage = "$_releases/tag/latest-build";

typedef VersionChanges = ({String version, String notes});
typedef UpdatePackage = ({String file, int size, String sha256});

class AppUpdate {
  final String version;

  /// What changed, newest version first.
  final List<VersionChanges> changes;

  /// The one for this system. Without it, only the download page can help.
  final UpdatePackage? package;

  const AppUpdate({
    required this.version,
    this.changes = const [],
    this.package,
  });

  factory AppUpdate.fromJson(Map<String, dynamic> json) {
    final package = json[Platform.operatingSystem] as Map<String, dynamic>?;
    return AppUpdate(
      version: json["version"] as String,
      changes: [
        for (final change in json["changes"] as List<dynamic>)
          (
            version: (change as Map<String, dynamic>)["version"] as String,
            notes: change["notes"] as String,
          ),
      ],
      package: package == null
          ? null
          : (
              file: package["file"] as String,
              size: package["size"] as int,
              sha256: package["sha256"] as String,
            ),
    );
  }

  /// The changes that a device with [current] does not have yet.
  List<VersionChanges> changesSince(String current) => [
    for (final change in changes)
      if (isNewerVersion(change.version, current)) change,
  ];
}

/// Whether [version] comes after [current]; both look like `0.12.0`.
bool isNewerVersion(String version, String current) {
  List<int> parts(String text) => [
    for (final part in text.split(".")) int.tryParse(part) ?? 0,
  ];
  final a = parts(version);
  final b = parts(current);
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// GitHub answered, but nothing has been published there.
class NoUpdatePublished implements Exception {
  const NoUpdatePublished();
}

abstract interface class UpdateClient {
  Future<AppUpdate> latest();

  /// Opens the download page if [update] has no package for this system.
  /// [onProgress] is given the downloaded share, from 0 to 1.
  Future<void> install(AppUpdate update, void Function(double) onProgress);
}

class GitHubUpdateClient implements UpdateClient {
  final String files;
  const GitHubUpdateClient({this.files = _files});

  Future<T> _get<T>(
    String file,
    Future<T> Function(HttpClientResponse reply) read,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse("$files/$file"));
      request.headers.set(HttpHeaders.userAgentHeader, "DictBund");
      final reply = await request.close().timeout(const Duration(seconds: 30));
      if (reply.statusCode == HttpStatus.notFound) {
        throw const NoUpdatePublished();
      }
      if (reply.statusCode != HttpStatus.ok) {
        throw HttpException("HTTP ${reply.statusCode}");
      }
      return await read(reply);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<AppUpdate> latest() => _get("update.json", (reply) async {
    final text = await reply
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 30));
    return AppUpdate.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  @override
  Future<void> install(
    AppUpdate update,
    void Function(double) onProgress,
  ) async {
    final package = update.package;
    if (package == null) return _openPage();
    if (Platform.isWindows) {
      final app = File(Platform.resolvedExecutable).parent;
      final String program;
      try {
        program = await unpackForWindows(app, package, onProgress);
      } on PathAccessException {
        // Installed where only an administrator may write.
        return _openPage();
      }
      // The new version waits for this one to end, takes its place and opens.
      await Process.start(
        program,
        ["--replace", "$pid"],
        workingDirectory: app.path,
        mode: ProcessStartMode.detached,
      );
      await ServicesBinding.instance.exitApplication(AppExitType.required);
      return;
    }
    final folder = Directory(
      p.join((await getTemporaryDirectory()).path, "updates"),
    );
    // The name carries the checksum, so a finished download is found again
    // after the system asked for the permission to install.
    final apk = File(p.join(folder.path, "${package.sha256}.apk"));
    if (!await apk.exists()) {
      if (await folder.exists()) await folder.delete(recursive: true);
      await folder.create(recursive: true);
      final part = File("${apk.path}.part");
      await _download(package, part, onProgress);
      await part.rename(apk.path);
    }
    if (!await AndroidBridge.instance.installPackage(apk.path)) {
      throw const FileSystemException("The installer did not open");
    }
  }

  Future<void> _download(
    UpdatePackage package,
    File target,
    void Function(double) onProgress,
  ) async {
    await _get(package.file, (reply) async {
      final sink = target.openWrite();
      var done = 0;
      try {
        await for (final chunk in reply.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          done += chunk.length;
          onProgress(done / package.size);
        }
      } finally {
        await sink.close();
      }
    });
    final sum = await sha256.bind(target.openRead()).first;
    if (sum.toString() != package.sha256) {
      throw const FormatException("The downloaded package is damaged");
    }
  }

  /// Unpacks the new version inside [app], the folder of the running one, so
  /// that its files only have to be moved. Returns the path of its program.
  Future<String> unpackForWindows(
    Directory app,
    UpdatePackage package,
    void Function(double) onProgress,
  ) async {
    final folder = Directory(p.join(app.path, ".update"));
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create();
    final zip = File(p.join(folder.path, "update.zip"));
    await _download(package, zip, onProgress);
    // Part of Windows since 2018. It is run in the folder because it cannot
    // be trusted with other letters than ASCII in a path.
    final tar = p.join(
      Platform.environment["SystemRoot"] ?? r"C:\Windows",
      "System32",
      "tar.exe",
    );
    final result = await Process.run(tar, [
      "-xf",
      "update.zip",
    ], workingDirectory: folder.path);
    final program = File(p.join(folder.path, "DictBund", "dictbund.exe"));
    if (result.exitCode != 0 || !await program.exists()) {
      throw FormatException("The package was not unpacked: ${result.stderr}");
    }
    await zip.delete();
    return program.path;
  }

  Future<void> _openPage() async {
    if (Platform.isWindows) {
      await Process.start("rundll32", [
        "url.dll,FileProtocolHandler",
        updatePage,
      ]);
    } else {
      await Process.start("xdg-open", [updatePage]);
    }
  }
}
