// Interactive book logo with a two-stage galgame-style easter egg:
// 1. Pull the top coral bookmark downward along its natural angle to flip the
//    book open in 3D and enlarge into the Normal CG (book-holding portrait).
// 2. Press and hold (~950 ms) on the brown book in her hands to trigger a
//    golden 3D flip into the Hide Ending CG (chin-resting smiling portrait).

import "dart:async";
import "dart:math" as math;

import "package:dictbund/ui/theme.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

/// Aspect ratio of `assets/about.webp` (640 x 627).
const _bookAspectRatio = 640.0 / 627.0;

/// Unit direction vector of the top coral ribbon (down-left ~22.3 deg).
const _ribbonDir = Offset(-0.380, 0.925);

/// How far a finger pulls the bookmark, and how long it then has to stay there,
/// before the book opens. A thumb resting on the small logo of a phone moves
/// enough to open it with the shorter pull that suits a mouse.
const _touchPull = 90.0;
const _touchHold = Duration(milliseconds: 200);

/// How long the bookmark gets by then: enough to show below the thumb.
const _touchStretch = _touchPull * 0.7;

const _normalCgAsset = "assets/easter_egg_book.jpg";
const _hideEndingCgAsset = "assets/easter_egg_smile.jpg";

/// Interactive book emblem shared by the Lookup empty state and About page.
///
/// The top coral-orange bookmark has a secret drag hit-area (no pointer cursor
/// change so it stays hidden). Dragging it downward smoothly pulls the silk
/// ribbon out of the pages and opens the book in 3D.
class InteractiveBookLogo extends StatefulWidget {
  final double size;

  /// Optional test hook to preview a fixed pull distance in logical pixels.
  final double? debugPull;

  const InteractiveBookLogo({super.key, this.size = 160, this.debugPull});

  @override
  State<InteractiveBookLogo> createState() => _InteractiveBookLogoState();
}

class _InteractiveBookLogoState extends State<InteractiveBookLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snapBack = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Animation<double>? _snapAnim;
  double _pull = 0;
  bool _dragging = false;
  bool _revealed = false;
  bool _triggeredThisDrag = false;
  bool _touch = false;
  double _fingerTravel = 0;
  Timer? _hold;

  double get _effectivePull => widget.debugPull ?? _pull;
  double get _triggerDistance => (widget.size * 0.22).clamp(28.0, 46.0);
  double get _maxVisualPull => _touch ? _touchStretch : _triggerDistance * 1.18;

  @override
  void dispose() {
    _hold?.cancel();
    _snapBack.dispose();
    super.dispose();
  }

  void _startSnapBack() {
    final start = _pull;
    if (start <= 0.1) {
      setState(() => _pull = 0);
      return;
    }
    _snapAnim = Tween<double>(
      begin: start,
      end: 0,
    ).animate(CurvedAnimation(parent: _snapBack, curve: Curves.elasticOut));
    _snapBack
      ..reset()
      ..removeListener(_onSnapTick)
      ..addListener(_onSnapTick)
      ..forward();
  }

  void _onSnapTick() {
    if (!mounted || _snapAnim == null) return;
    setState(() => _pull = _snapAnim!.value.clamp(0.0, _maxVisualPull));
  }

  void _onDragStart(DragStartDetails details) {
    if (_revealed) return;
    _snapBack.stop();
    _dragging = true;
    _triggeredThisDrag = false;
    _touch = details.kind != PointerDeviceKind.mouse;
    _fingerTravel = 0;
    unawaited(HapticFeedback.selectionClick());
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_dragging || _revealed || _triggeredThisDrag) return;
    // Use vertical drag so pulling the bookmark cleanly wins the gesture arena
    // inside SingleChildScrollView on both the Lookup and About pages.
    if (_touch) {
      _onTouchPull(details.delta.dy);
      return;
    }
    final next = (_pull + details.delta.dy * 0.92).clamp(0.0, _maxVisualPull);
    if (next == _pull) return;
    setState(() => _pull = next);
    if (_pull >= _triggerDistance) _trigger();
  }

  /// The bookmark follows the finger at first and then less and less, as if it
  /// were stuck in the pages.
  void _onTouchPull(double dy) {
    _fingerTravel = math.max(0, _fingerTravel + dy);
    final done = math.min(1.0, _fingerTravel / _touchPull);
    setState(() => _pull = _touchPull * (done - 0.3 * done * done));
    if (_fingerTravel >= _touchPull) {
      _hold ??= Timer(_touchHold, _trigger);
    } else {
      _hold?.cancel();
      _hold = null;
    }
  }

  void _trigger() {
    _hold = null;
    if (!mounted || !_dragging) return;
    _triggeredThisDrag = true;
    _dragging = false;
    unawaited(HapticFeedback.mediumImpact());
    unawaited(_openBookOverlay());
  }

  void _onDragEnd(DragEndDetails details) => _onDragCancel();

  void _onDragCancel() {
    _hold?.cancel();
    _hold = null;
    if (!_dragging) return;
    _dragging = false;
    if (!_triggeredThisDrag) {
      _startSnapBack();
    }
  }

  Future<void> _openBookOverlay() async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      _startSnapBack();
      return;
    }
    final topLeft = box.localToGlobal(Offset.zero);
    final originRect = topLeft & box.size;
    // Precache both CGs so neither the initial open nor the hide-ending flip
    // ever flashes while decoding.
    unawaited(precacheImage(const AssetImage(_normalCgAsset), context));
    unawaited(precacheImage(const AssetImage(_hideEndingCgAsset), context));
    setState(() => _revealed = true);
    await Navigator.of(context, rootNavigator: true).push<void>(
      _BookRevealRoute(originRect: originRect, palette: Palette.of(context)),
    );
    if (!mounted) return;
    setState(() {
      _revealed = false;
      _pull = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.size;
    final height = width / _bookAspectRatio;
    final pull = _effectivePull;
    final progress = (pull / _triggerDistance).clamp(0.0, 1.0);
    final offset = Offset(_ribbonDir.dx * pull, _ribbonDir.dy * pull);

    // Subtle anticipation tilt & lift while tugging the bookmark.
    final bookBody = Transform.translate(
      offset: Offset(0, -1.8 * progress),
      child: Transform.rotate(
        angle: -0.024 * progress,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Image.asset(
              "assets/about.webp",
              width: width,
              height: height,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              semanticLabel: "DictBund",
            ),
            // Keep Stack child slots fixed-length so the drag GestureDetector
            // is never remounted mid-drag when pull crosses 0.35.
            Positioned.fill(
              child: IgnorePointer(
                child: pull > 0.35
                    ? Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _RibbonNeckPainter(pullOffset: offset),
                            ),
                          ),
                          Positioned.fill(
                            child: Transform.translate(
                              offset: offset,
                              child: ClipPath(
                                clipper: const _TopRibbonTailClipper(),
                                child: Image.asset(
                                  "assets/about.webp",
                                  width: width,
                                  height: height,
                                  fit: BoxFit.fill,
                                  filterQuality: FilterQuality.medium,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            // Hidden drag hit-target placed precisely over the top coral
            // bookmark (generous touch padding for phones, no cursor hint).
            Positioned(
              key: const ValueKey("bookEasterEggHitArea"),
              left: width * 0.13,
              top: height * 0.40,
              width: width * 0.21,
              height: height * 0.24,
              child: GestureDetector(
                key: const ValueKey("bookEasterEggRibbon"),
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: _onDragStart,
                onVerticalDragUpdate: _onDragUpdate,
                onVerticalDragEnd: _onDragEnd,
                onVerticalDragCancel: _onDragCancel,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );

    return SizedBox(
      width: width,
      height: height,
      child: Opacity(opacity: _revealed ? 0.0 : 1.0, child: bookBody),
    );
  }
}

/// Clips the straight body + starburst + V-notched tail of the top coral
/// bookmark directly out of `assets/about.webp` (640 x 627).
class _TopRibbonTailClipper extends CustomClipper<Path> {
  const _TopRibbonTailClipper();

  @override
  Path getClip(Size s) {
    final w = s.width;
    final h = s.height;
    // Start just below the crease shadow (right above the starburst emblem)
    // so the sliding tail carries no duplicate shadow band.
    return Path()
      ..moveTo(w * 0.200, h * 0.478)
      ..lineTo(w * 0.289, h * 0.501)
      ..lineTo(w * 0.251, h * 0.598)
      ..lineTo(w * 0.220, h * 0.545)
      ..lineTo(w * 0.160, h * 0.573)
      ..close();
  }

  @override
  bool shouldReclip(covariant _TopRibbonTailClipper oldClipper) => false;
}

/// Paints the seamless coral-orange silk extension between the book crease and
/// the slid ribbon tail, matching the ink outlines and warm inner trim lines
/// of `assets/about.webp`.
class _RibbonNeckPainter extends CustomPainter {
  final Offset pullOffset;

  const _RibbonNeckPainter({required this.pullOffset});

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;

    final tl = Offset(w * 0.214, h * 0.452);
    final tr = Offset(w * 0.296, h * 0.474);
    final overlap = _ribbonDir * (w * 0.044);
    final bl = tl + pullOffset + overlap;
    final br = tr + pullOffset + overlap;

    final bodyPath = Path()
      ..moveTo(tl.dx, tl.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(br.dx, br.dy)
      ..lineTo(bl.dx, bl.dy)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: const [Color(0xFFDD6844), Color(0xFFE77B54), Color(0xFFD65E3B)],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromPoints(tl, br));
    canvas.drawPath(bodyPath, fillPaint);

    final shadowBottomL = tl + _ribbonDir * (w * 0.045);
    final shadowBottomR = tr + _ribbonDir * (w * 0.045);
    final shadowPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF4A2218).withValues(alpha: 0.26),
          const Color(0xFF4A2218).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromPoints(tl, shadowBottomR));
    canvas.drawPath(
      Path()
        ..moveTo(tl.dx, tl.dy)
        ..lineTo(tr.dx, tr.dy)
        ..lineTo(shadowBottomR.dx, shadowBottomR.dy)
        ..lineTo(shadowBottomL.dx, shadowBottomL.dy)
        ..close(),
      shadowPaint,
    );

    final across = tr - tl;
    final trimPaint = Paint()
      ..color = const Color(0xFFF3BA95).withValues(alpha: 0.85)
      ..strokeWidth = (w * 0.0065).clamp(0.9, 1.8)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(tl + across * 0.09, bl + across * 0.09, trimPaint);
    canvas.drawLine(tl + across * 0.90, bl + across * 0.90, trimPaint);

    final inkPaint = Paint()
      ..color = const Color(0xFF4C2217)
      ..strokeWidth = (w * 0.0085).clamp(1.1, 2.2)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(tl, bl, inkPaint);
    canvas.drawLine(tr, br, inkPaint);
  }

  @override
  bool shouldRepaint(covariant _RibbonNeckPainter oldDelegate) =>
      oldDelegate.pullOffset != pullOffset;
}

/// Modal route that lifts the book from [originRect], flips it open in 3D
/// perspective, and unfolds the enlarged framed portrait at center screen.
class _BookRevealRoute extends PageRoute<void> {
  final Rect originRect;
  final Palette palette;

  _BookRevealRoute({required this.originRect, required this.palette});

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => "Close";

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 620);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 440);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _BookRevealStage(
    animation: animation,
    originRect: originRect,
    palette: palette,
  );
}

class _BookRevealStage extends StatefulWidget {
  final Animation<double> animation;
  final Rect originRect;
  final Palette palette;

  const _BookRevealStage({
    required this.animation,
    required this.originRect,
    required this.palette,
  });

  @override
  State<_BookRevealStage> createState() => _BookRevealStageState();
}

class _BookRevealStageState extends State<_BookRevealStage>
    with TickerProviderStateMixin {
  /// Press-and-hold charge on the brown book (~950 ms) to unlock Hide Ending.
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
    reverseDuration: const Duration(milliseconds: 240),
  );

  /// 3D golden flip from Normal CG (book-holding) to Hide Ending CG (smiling).
  late final AnimationController _endingFlip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );

  bool _holdingBook = false;
  bool _chargeHapticSent = false;
  bool _hideEnding = false;
  Offset? _holdDownPos;

  @override
  void initState() {
    super.initState();
    _hold.addListener(_onHoldTick);
    _hold.addStatusListener(_onHoldStatus);
  }

  @override
  void dispose() {
    _hold.removeListener(_onHoldTick);
    _hold.removeStatusListener(_onHoldStatus);
    _hold.dispose();
    _endingFlip.dispose();
    super.dispose();
  }

  void _onHoldTick() {
    if (_holdingBook && !_chargeHapticSent && _hold.value >= 0.22) {
      _chargeHapticSent = true;
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _onHoldStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_hideEnding) {
      _holdingBook = false;
      _holdDownPos = null;
      _hideEnding = true;
      unawaited(HapticFeedback.heavyImpact());
      unawaited(_endingFlip.forward(from: 0));
      _hold.reset();
    }
  }

  void _onBookPointerDown(PointerDownEvent event) {
    if (_hideEnding ||
        _endingFlip.isAnimating ||
        widget.animation.value < 0.95) {
      return;
    }
    _holdingBook = true;
    _chargeHapticSent = false;
    _holdDownPos = event.position;
    unawaited(_hold.forward(from: 0));
  }

  void _onBookPointerMove(PointerMoveEvent event) {
    if (!_holdingBook || _holdDownPos == null) return;
    if ((event.position - _holdDownPos!).distance > 30) {
      _cancelHold();
    }
  }

  void _onBookPointerUp(PointerUpEvent event) {
    if (!_holdingBook) return;
    final quickTap = _hold.value < 0.24;
    _holdingBook = false;
    _holdDownPos = null;
    if (quickTap) {
      _hold.reset();
      unawaited(Navigator.of(context).maybePop());
    } else {
      unawaited(_hold.reverse());
    }
  }

  void _cancelHold() {
    if (!_holdingBook) return;
    _holdingBook = false;
    _holdDownPos = null;
    unawaited(_hold.reverse());
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final availW = math.max(180.0, screen.width - safe.horizontal - 32.0);
    final availH = math.max(180.0, screen.height - safe.vertical - 48.0);
    final side = math.min(math.min(availW, availH) * 0.92, 560.0);
    final targetRect = Rect.fromCenter(
      center: Offset(screen.width / 2, screen.height / 2),
      width: side,
      height: side,
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.transparent,
          child: AnimatedBuilder(
            animation: Listenable.merge([widget.animation, _hold, _endingFlip]),
            builder: (context, child) {
              final raw = widget.animation.value;
              final moveT = Curves.easeOutCubic.transform(raw);
              final rect = Rect.lerp(widget.originRect, targetRect, moveT)!;
              final scrimAlpha = Curves.easeOut.transform(raw) * 0.60;

              // Route open/close 3D rotation around split = 0.46.
              const split = 0.46;
              final showPortrait = raw >= split;
              double routeAngle;
              double routeSheen;
              if (!showPortrait) {
                final t = Curves.easeInCubic.transform(raw / split);
                routeAngle = -t * (math.pi / 2);
                routeSheen = t * 0.24;
              } else {
                final t = Curves.easeOutBack.transform(
                  ((raw - split) / (1.0 - split)).clamp(0.0, 1.0),
                );
                routeAngle = (1.0 - t) * (math.pi / 2);
                routeSheen = (1.0 - t.clamp(0.0, 1.0)) * 0.22;
              }

              // Hide Ending second-stage 3D flip (0 -> -pi/2 | +pi/2 -> 0).
              final flipV = _endingFlip.value;
              final showSmileCg = _hideEnding && flipV >= 0.48;
              double flipAngle = 0;
              double flipSheen = 0;
              if (_hideEnding && flipV < 1.0) {
                if (flipV < 0.48) {
                  final t = Curves.easeInCubic.transform(flipV / 0.48);
                  flipAngle = -t * (math.pi / 2);
                  flipSheen = t * 0.34;
                } else {
                  final t = Curves.easeOutBack.transform(
                    ((flipV - 0.48) / 0.52).clamp(0.0, 1.0),
                  );
                  flipAngle = (1.0 - t) * (math.pi / 2);
                  flipSheen = (1.0 - t.clamp(0.0, 1.0)) * 0.30;
                }
              }

              // Subtle golden charge glow while holding the brown book.
              final holdCharge = ((_hold.value - 0.18) / 0.82).clamp(0.0, 1.0);
              final chargeScale =
                  1.0 + 0.018 * Curves.easeOut.transform(holdCharge);

              final matrix = Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(routeAngle + flipAngle);

              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      key: const ValueKey("bookEasterEggScrim"),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).maybePop(),
                      child: ColoredBox(
                        color: const Color(0xFF1F1611)
                            .withValues(alpha: scrimAlpha),
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: rect,
                    child: Transform.scale(
                      scale: chargeScale,
                      child: Transform(
                        alignment: Alignment.center,
                        transform: matrix,
                        child: showPortrait
                            ? _PortraitCard(
                                key: ValueKey(
                                  showSmileCg
                                      ? "bookEasterEggSmile"
                                      : "bookEasterEggBook",
                                ),
                                asset: showSmileCg
                                    ? _hideEndingCgAsset
                                    : _normalCgAsset,
                                palette: widget.palette,
                                sheen: math.max(routeSheen, flipSheen),
                                holdCharge: showSmileCg ? 0.0 : holdCharge,
                                onTapClose: () =>
                                    Navigator.of(context).maybePop(),
                                enableBookHold: !_hideEnding && raw >= 0.95,
                                onBookDown: _onBookPointerDown,
                                onBookMove: _onBookPointerMove,
                                onBookUp: _onBookPointerUp,
                                onBookCancel: (_) => _cancelHold(),
                              )
                            : _BookFace(sheen: routeSheen),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BookFace extends StatelessWidget {
  final double sheen;
  const _BookFace({required this.sheen});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Image.asset(
        "assets/about.webp",
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
      if (sheen > 0.01)
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.transparent,
                  const Color(0xFFFFF3DD).withValues(alpha: sheen),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _PortraitCard extends StatelessWidget {
  final String asset;
  final Palette palette;
  final double sheen;
  final double holdCharge;
  final VoidCallback onTapClose;
  final bool enableBookHold;
  final PointerDownEventListener onBookDown;
  final PointerMoveEventListener onBookMove;
  final PointerUpEventListener onBookUp;
  final PointerCancelEventListener onBookCancel;

  const _PortraitCard({
    super.key,
    required this.asset,
    required this.palette,
    required this.sheen,
    required this.holdCharge,
    required this.onTapClose,
    required this.enableBookHold,
    required this.onBookDown,
    required this.onBookMove,
    required this.onBookUp,
    required this.onBookCancel,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: radius,
        border: Border.all(
          color: Color.lerp(
            palette.gold.withValues(alpha: 0.72),
            const Color(0xFFFFD891),
            holdCharge,
          )!,
          width: 1.5 + holdCharge * 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1C120B).withValues(alpha: 0.36),
            blurRadius: 34,
            offset: const Offset(0, 14),
          ),
          if (holdCharge > 0.01)
            BoxShadow(
              color: const Color(0xFFEBC074)
                  .withValues(alpha: 0.45 * holdCharge),
              blurRadius: 26 * holdCharge + 8,
              spreadRadius: 2 * holdCharge,
            ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              return Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    key: const ValueKey("bookEasterEggPortrait"),
                    behavior: HitTestBehavior.opaque,
                    onTap: onTapClose,
                    child: Image.asset(
                      asset,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                      semanticLabel: "DictBund Easter Egg",
                    ),
                  ),
                  if (holdCharge > 0.01)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(-0.06, 0.78),
                            radius: 0.45 + 0.30 * holdCharge,
                            colors: [
                              const Color(0xFFFFE7B8)
                                  .withValues(alpha: 0.36 * holdCharge),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (sheen > 0.01)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              const Color(0xFFFFF3DD).withValues(alpha: sheen),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  // Secret press-and-hold region over the brown book she holds.
                  if (enableBookHold)
                    Positioned(
                      left: w * 0.28,
                      top: h * 0.75,
                      width: w * 0.38,
                      height: h * 0.25,
                      child: Listener(
                        key: const ValueKey("bookEasterEggHoldTarget"),
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: onBookDown,
                        onPointerMove: onBookMove,
                        onPointerUp: onBookUp,
                        onPointerCancel: onBookCancel,
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
