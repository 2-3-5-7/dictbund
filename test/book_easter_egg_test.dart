import "package:dictbund/ui/book_easter_egg.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter/gestures.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

void main() {
  Widget harness() => MaterialApp(
    theme: buildTheme(Palette.light),
    home: const Scaffold(
      body: Center(
        child: SingleChildScrollView(child: InteractiveBookLogo(size: 180)),
      ),
    ),
  );

  Future<void> pullBookmarkOpen(WidgetTester tester) async {
    final ribbon = find.byKey(const ValueKey("bookEasterEggRibbon"));
    final gesture = await tester.startGesture(tester.getCenter(ribbon));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(-4, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets("short bookmark pull snaps back without opening overlay", (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    final ribbon = find.byKey(const ValueKey("bookEasterEggRibbon"));
    expect(ribbon, findsOneWidget);

    await tester.drag(ribbon, const Offset(-6, 16));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey("bookEasterEggBook")), findsNothing);
  });

  testWidgets("a finger has to pull far and stay there", (tester) async {
    await tester.pumpWidget(harness());
    final ribbon = find.byKey(const ValueKey("bookEasterEggRibbon"));
    final book = find.byKey(const ValueKey("bookEasterEggBook"));

    // Far enough for a mouse, and held.
    final short = await tester.startGesture(tester.getCenter(ribbon));
    for (var i = 0; i < 8; i++) {
      await short.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 500));
    await short.up();
    await tester.pumpAndSettle();
    expect(book, findsNothing);

    // Far, but only in passing.
    final swipe = await tester.startGesture(tester.getCenter(ribbon));
    for (var i = 0; i < 15; i++) {
      await swipe.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await swipe.up();
    await tester.pumpAndSettle();
    expect(book, findsNothing);
  });

  testWidgets("a mouse opens the book with a shorter pull", (tester) async {
    await tester.pumpWidget(harness());
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey("bookEasterEggRibbon"))),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(-4, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey("bookEasterEggBook")), findsOneWidget);
  });

  testWidgets(
    "pulling bookmark opens Normal CG and quick tap on book still closes it",
    (tester) async {
      await tester.pumpWidget(harness());
      await pullBookmarkOpen(tester);

      expect(find.byKey(const ValueKey("bookEasterEggBook")), findsOneWidget);
      expect(find.byKey(const ValueKey("bookEasterEggSmile")), findsNothing);

      // A quick tap on the brown book area closes normally (no accidental trigger).
      await tester.tap(find.byKey(const ValueKey("bookEasterEggHoldTarget")));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey("bookEasterEggBook")), findsNothing);
    },
  );

  testWidgets("pressing and holding the brown book unlocks Hide Ending CG", (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await pullBookmarkOpen(tester);

    final holdTarget = find.byKey(const ValueKey("bookEasterEggHoldTarget"));
    expect(holdTarget, findsOneWidget);

    // Hold for ~1s to unlock Hide Ending (first pump starts the AnimationController ticker).
    final hold = await tester.startGesture(tester.getCenter(holdTarget));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await hold.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey("bookEasterEggSmile")), findsOneWidget);
    expect(find.byKey(const ValueKey("bookEasterEggBook")), findsNothing);

    // Tapping anywhere on Hide Ending closes back into the book.
    await tester.tap(find.byKey(const ValueKey("bookEasterEggPortrait")));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey("bookEasterEggSmile")), findsNothing);
  });
}
