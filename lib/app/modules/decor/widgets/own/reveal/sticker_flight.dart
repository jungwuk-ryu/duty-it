import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/decor/widgets/own/reveal/new_sticker.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_landing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Takes a new sticker from where it was looked at to the cell it has from now
/// on. It is above all pages, so that the one it came from can go meanwhile.
class StickerFlight extends StatefulWidget {
  const StickerFlight._({
    required this.id,
    required this.sticker,
    required this.from,
    required this.turn,
    required this.shade,
    required this.table,
    required this.words,
    required this.onGone,
    required this.onEnd,
  });

  final String id;
  final NewSticker sticker;
  final Rect from;
  final Offset turn;
  final Color shade;
  final Widget table;
  final Widget words;
  final VoidCallback onGone;
  final VoidCallback onEnd;

  /// Sends the [sticker] with the [id] off [from] where it is, turned by
  /// [turn]. The [words] about it go first, and then the [table] it was on.
  /// Calls [onGone] when none of this is needed any longer.
  static void start(
    BuildContext context, {
    required String id,
    required NewSticker sticker,
    required Rect from,
    required Offset turn,
    required Color shade,
    required Widget table,
    required Widget words,
    required VoidCallback onGone,
  }) {
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => StickerFlight._(
        id: id,
        sticker: sticker,
        from: from,
        turn: turn,
        shade: shade,
        table: table,
        words: words,
        onGone: onGone,
        onEnd: () => entry
          ..remove()
          ..dispose(),
      ),
    );
    StickerLanding.expected.value = id;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  @override
  State<StickerFlight> createState() => _StickerFlightState();
}

class _StickerFlightState extends State<StickerFlight>
    with SingleTickerProviderStateMixin {
  /// From when on the sticker is in its cell. What flew there fades away.
  static const _landed = .88;

  late final _flying =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 860),
        )
        ..addListener(_follow)
        ..addStatusListener(_onEnd);
  late final _table = _fading(.05, .46);
  late final _words = _fading(0, .16);

  CurvedAnimation _fading(double from, double to) => CurvedAnimation(
    parent: ReverseAnimation(_flying),
    curve: Interval(1 - to, 1 - from, curve: Curves.easeInOut),
  );

  /// Where its cell is, which may still be moving.
  Rect? _goal;
  bool _hasLanded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_flying.forward());
  }

  @override
  void dispose() {
    _table.dispose();
    _words.dispose();
    _flying.dispose();
    // Cells cannot be told while the tree is taken down.
    if (!_hasLanded) scheduleMicrotask(_arrive);
    widget.onGone();
    super.dispose();
  }

  void _arrive() {
    if (StickerLanding.expected.value == widget.id) {
      StickerLanding.expected.value = null;
    }
  }

  void _follow() {
    final cell = StickerLanding.of(widget.id);
    if (cell != null) {
      if (_goal == null) {
        cell.showOnScreen(
          // All of its cell.
          rect: (Offset.zero & cell.size).inflate(20),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOutCubic,
        );
      }
      _goal = MatrixUtils.transformRect(
        cell.getTransformTo(context.findRenderObject()),
        Offset.zero & cell.size,
      );
    }
    if (_hasLanded || _flying.value < _landed) return;
    _hasLanded = true;
    _arrive();
    if (_goal != null) unawaited(HapticFeedback.lightImpact());
  }

  void _onEnd(AnimationStatus status) {
    if (status.isCompleted) widget.onEnd();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: _table,
            child: RepaintBoundary(child: widget.table),
          ),
          FadeTransition(opacity: _words, child: widget.words),
          CustomPaint(painter: _FlightPainter(this)),
        ],
      ),
    ),
  );
}

class _FlightPainter extends CustomPainter {
  _FlightPainter(this.flight) : super(repaint: flight._flying);

  final _StickerFlightState flight;

  @override
  void paint(Canvas canvas, Size size) {
    final StickerFlight(:sticker, :from, :turn, :shade) = flight.widget;
    final t = flight._flying.value;
    const landed = _StickerFlightState._landed;
    final way = Curves.easeInOutCubic.transform(math.min(1, t / landed));
    // Without a cell it leaves for where they are.
    final goal =
        flight._goal ??
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height + 40),
          width: from.width * .15,
          height: from.height * .15,
        );

    // It is lifted first, and comes down on its cell from above.
    final over = Offset(
      ui.lerpDouble(from.center.dx, goal.center.dx, .62)!,
      math.min(from.center.dy, goal.center.dy) - 36,
    );
    final center = Offset.lerp(
      Offset.lerp(from.center, over, way),
      Offset.lerp(over, goal.center, way),
      way,
    )!;
    final lift = 1 + .05 * math.sin(math.min(1, t / .34) * math.pi);
    final scale = math.pow(goal.width / from.width, way) * lift;
    final arc = math.sin(way * math.pi);
    final side = goal.center.dx < from.center.dx ? -1 : 1;
    final fades = ((1 - t) / (1 - landed)).clamp(0.0, 1.0);

    if (fades < 1) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, fades));
    }
    sticker.paint(
      canvas,
      center: center,
      size: from.size,
      scale: scale.toDouble(),
      turn: turn * (1 - way) + Offset(.18 * arc, .42 * arc * side),
      spin: .20 * arc * side,
      high: 1 - way,
      shade: shade.withValues(alpha: shade.a * (1 - way)),
    );
    if (fades < 1) canvas.restore();
  }

  @override
  bool shouldRepaint(_FlightPainter old) => false;
}
