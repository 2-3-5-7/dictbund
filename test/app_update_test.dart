import "dart:io";

import "package:crypto/crypto.dart";
import "package:dictbund/api/app_update.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;

void main() {
  test("the package for this system is taken, if there is one", () {
    Map<String, dynamic> json(String system) => {
      "version": "1.2.3",
      "changes": <dynamic>[],
      system: {"file": "a.zip", "size": 5, "sha256": "ab"},
    };
    expect(AppUpdate.fromJson(json(Platform.operatingSystem)).package, (
      file: "a.zip",
      size: 5,
      sha256: "ab",
    ));
    expect(AppUpdate.fromJson(json("other")).package, isNull);
  });

  test("a new Windows version is unpacked beside the old one", () async {
    if (!Platform.isWindows) return markTestSkipped("Windows only");
    final root = await Directory.systemTemp.createTemp("dictbund 词典");
    addTearDown(() => root.delete(recursive: true));
    final exe = File(p.join(root.path, "DictBund", "dictbund.exe"));
    await exe.create(recursive: true);
    await exe.writeAsString("new");
    final packed = await Process.run("tar", [
      "-a",
      "-cf",
      "new.zip",
      "DictBund",
    ], workingDirectory: root.path);
    expect(packed.exitCode, 0, reason: "${packed.stderr}");
    final bytes = await File(p.join(root.path, "new.zip")).readAsBytes();

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.add(bytes);
      await request.response.close();
    });
    final client = GitHubUpdateClient(files: "http://127.0.0.1:${server.port}");
    final app = await Directory(p.join(root.path, "应用")).create();
    final folder = Directory(p.join(app.path, ".update"));
    // What an update that did not finish has left behind.
    await File(p.join(folder.path, "old")).create(recursive: true);

    final sum = sha256.convert(bytes).toString();
    final good = (file: "new.zip", size: bytes.length, sha256: sum);
    final shares = <double>[];
    final program = await client.unpackForWindows(app, good, shares.add);
    expect(program, p.join(folder.path, "DictBund", "dictbund.exe"));
    expect(await File(program).readAsString(), "new");
    expect(shares.last, 1);
    final left = await folder.list().map((e) => p.basename(e.path)).toList();
    expect(left, ["DictBund"]);

    final bad = (file: "new.zip", size: bytes.length, sha256: "wrong");
    await expectLater(
      client.unpackForWindows(app, bad, (_) {}),
      throwsFormatException,
    );
  });
}
