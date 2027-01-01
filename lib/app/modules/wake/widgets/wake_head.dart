import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:flutter/material.dart';

/// What rings, the time, and what it is for, in the sky over the window.
class WakeHead extends StatelessWidget {
  const WakeHead({
    super.key,
    required this.label,
    required this.now,
    required this.isSounding,
    this.line = '',
  });

  final String label;

  /// Korea's wall clock.
  final DateTime Function() now;
  final String line;

  /// Whether the bell swings.
  final bool isSounding;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            _Bell(swings: isSounding),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -.35,
                height: 1.4,
              ),
            ),
          ],
        ),
        DutyClock(
          read: now,
          builder: (context, now) => Text(
            DutyWords.clockOf(now),
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 96,
              fontWeight: FontWeight.w700,
              letterSpacing: -4.3,
              height: 1.08,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (line.isNotEmpty) ...[
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                line,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (isSounding) ...[const SizedBox(width: 7), const _Bars()],
            ],
          ),
        ],
      ],
    ),
  );
}

/// Goes round and round for as long as it is there, unless motion is off.
abstract class _LoopState<W extends StatefulWidget> extends State<W>
    with SingleTickerProviderStateMixin {
  late final loop = AnimationController(vsync: this, duration: lasts);

  Duration get lasts;
  bool get goes => true;

  void _follow() {
    if (goes && !MediaQuery.disableAnimationsOf(context)) {
      if (!loop.isAnimating) unawaited(loop.repeat());
    } else {
      loop
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(W oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    loop.dispose();
    super.dispose();
  }
}

class _Bell extends StatefulWidget {
  const _Bell({required this.swings});

  final bool swings;

  @override
  State<_Bell> createState() => _BellState();
}

class _BellState extends _LoopState<_Bell> {
  @override
  Duration get lasts => const Duration(milliseconds: 1100);

  @override
  bool get goes => widget.swings;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: loop,
      builder: (context, bell) => Transform.rotate(
        // Twice to either side, then it hangs still.
        angle: loop.value < .5
            ? math.sin(loop.value * 4 * math.pi * 2) * 13 * math.pi / 180
            : 0,
        alignment: const Alignment(0, -.8),
        child: bell,
      ),
      child: const Icon(
        Icons.notifications_none_rounded,
        size: 19,
        color: Colors.white,
        applyTextScaling: true,
      ),
    ),
  );
}

/// Four bars that say it makes a sound.
class _Bars extends StatefulWidget {
  const _Bars();

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends _LoopState<_Bars> {
  @override
  Duration get lasts => const Duration(seconds: 1);

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _BarsPainter(loop), size: const Size(21, 14)),
  );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.loop) : super(repaint: loop);

  final Animation<double> loop;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    for (var bar = 0; bar < 4; bar++) {
      final at = (loop.value - bar * .12) % 1;
      final height = 4 + 10 * (.5 - .5 * math.cos(at * 2 * math.pi));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar * 6, size.height - height, 3, height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter oldDelegate) => oldDelegate.loop != loop;
}
