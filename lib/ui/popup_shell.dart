// Translucent half-screen floating lookup sheet used on Android when DictBund
// is invoked from the system text-selection menu (ACTION_PROCESS_TEXT) or
// Share sheet (ACTION_SEND). Reuses LookupPage directly with zero duplicated
// dictionary/preset logic.

import "dart:async";
import "dart:math" as math;

import "package:dictbund/platform/android_bridge.dart";
import "package:dictbund/ui/lookup_page.dart";
import "package:dictbund/ui/strings.dart";
import "package:dictbund/ui/theme.dart";
import "package:material_ui/material_ui.dart";

class PopupLookupShell extends StatefulWidget {
  const PopupLookupShell({super.key});

  @override
  State<PopupLookupShell> createState() => _PopupLookupShellState();
}

class _PopupLookupShellState extends State<PopupLookupShell> {
  static const _defaultFraction = 0.66;
  static const _minFraction = 0.42;
  static const _maxFraction = 0.92;
  static const _dismissFraction = 0.30;

  double _fraction = _defaultFraction;
  String _currentQuery = "";

  void _close() => unawaited(AndroidBridge.instance.closePopup());

  void _openFull() =>
      unawaited(AndroidBridge.instance.openFullApp(_currentQuery));

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final palette = Palette.of(context);
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    // What the status bar and the keyboard leave; little in landscape.
    final available = math.max(
      0.0,
      screenHeight - media.padding.top - media.viewInsets.bottom - 12,
    );
    final sheetHeight = (screenHeight * _fraction).clamp(
      math.min<double>(240, available),
      available,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GestureDetector(
              key: const ValueKey("popupBackdrop"),
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: const SizedBox.expand(),
            ),
          ),
          Container(
            key: const ValueKey("popupSheet"),
            height: sheetHeight,
            decoration: BoxDecoration(
              color: palette.paper,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              border: Border(top: BorderSide(color: palette.line)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2A000000),
                  blurRadius: 18,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      key: const ValueKey("popupDragHandle"),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (details) {
                        if (screenHeight <= 0) return;
                        setState(() {
                          _fraction =
                              (_fraction - details.delta.dy / screenHeight)
                                  .clamp(0.18, _maxFraction);
                        });
                      },
                      onVerticalDragEnd: (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (velocity > 650 || _fraction < _dismissFraction) {
                          _close();
                          return;
                        }
                        if (velocity < -650) {
                          setState(() => _fraction = _maxFraction);
                          return;
                        }
                        if (_fraction < _minFraction) {
                          setState(() => _fraction = _defaultFraction);
                        }
                      },
                      child: SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 38,
                              height: 4,
                              decoration: BoxDecoration(
                                color: palette.line,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            Positioned(
                              right: 6,
                              top: 2,
                              bottom: 2,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    key: const ValueKey("popupExpandBtn"),
                                    tooltip: s.popupOpenFull,
                                    constraints: const BoxConstraints.tightFor(
                                      width: 40,
                                      height: 40,
                                    ),
                                    padding: EdgeInsets.zero,
                                    iconSize: 18,
                                    color: palette.inkSoft,
                                    onPressed: _openFull,
                                    icon: const Icon(Icons.open_in_full),
                                  ),
                                  IconButton(
                                    key: const ValueKey("popupCloseBtn"),
                                    tooltip: s.cancel,
                                    constraints: const BoxConstraints.tightFor(
                                      width: 40,
                                      height: 40,
                                    ),
                                    padding: EdgeInsets.zero,
                                    iconSize: 18,
                                    color: palette.inkSoft,
                                    onPressed: _close,
                                    icon: const Icon(Icons.close),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: LookupPage(
                        onQueryChanged: (q) => _currentQuery = q,
                        onOpenFullApp: _openFull,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
