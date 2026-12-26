import "package:dictbund/web/css_preview.dart";
import "package:flutter_inappwebview/flutter_inappwebview.dart";
import "package:flutter_test/flutter_test.dart";

class _Browser extends Fake implements InAppWebViewController {
  final scripts = <String>[];
  bool opened = false;
  late Function callback;

  @override
  dynamic noSuchMethod(Invocation call) {
    switch (call.memberName) {
      case #evaluateJavascript:
        scripts.add(call.namedArguments[#source] as String);
        return Future<dynamic>.value(true);
      case #addJavaScriptHandler:
        callback = call.namedArguments[#callback] as Function;
        return null;
      case #openDevTools:
        opened = true;
        return Future<void>.value();
      default:
        return super.noSuchMethod(call);
    }
  }
}

void main() {
  testWidgets(
    "CSS updates are debounced, cleared and replayed after navigation",
    (tester) async {
      final web = _Browser();
      final preview = CssPreview("body { color: red }")..attach(web);
      await preview.loaded();
      expect(web.scripts.single, contains("color: red"));
      preview.edit("old");
      preview.edit("body {color: green}");
      await tester.pump(const Duration(milliseconds: 165));
      expect(web.scripts.length, 2);
      expect(web.scripts.last, contains("color: green"));
      preview.toggle();
      expect(web.scripts.last, contains('var css = "";'));
      preview.loading();
      preview.edit("after");
      await tester.pump(const Duration(milliseconds: 165));
      expect(web.scripts.length, 3);
      await preview.loaded();
      preview.toggle();
      expect(web.scripts.last, contains("after"));
      preview.edit("");
      await tester.pump(const Duration(milliseconds: 165));
      expect(web.scripts.last, contains('var css = "";'));
      preview.dispose();
    },
  );

  test(
    "inspector accepts one selection per explicit request and opens DevTools",
    () async {
      final web = _Browser();
      final preview = CssPreview("")..attach(web);
      await preview.loaded();
      final data = [
        [
          {"css": "a.link", "count": 3},
          {"css": "p {color:red}", "count": 1},
        ],
      ];
      web.callback(data);
      expect(preview.matches, isEmpty);
      await preview.pick();
      expect(web.scripts.last, startCssPicker);
      web.callback(data);
      expect(preview.matches.single, (css: "a.link", count: 3));
      expect(preview.picking, isFalse);
      await preview.devTools();
      expect(web.opened, isTrue);
      preview.dispose();
    },
  );
}
