import 'dart:math' as math;

import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// How the orb moves.
enum OrbMotion {
  /// Breathes slowly, its light turning: the assistant is there.
  idle,

  /// Breathes quickly inside a turning ring: the assistant is working.
  thinking,

  /// Holds still.
  still,
}

/// The assistant's mark: a soft coral sphere with a light turning inside it.
class AssistantOrb extends StatefulWidget {
  const AssistantOrb({
    super.key,
    this.size = 30,
    this.motion = OrbMotion.idle,
    this.halo = false,
    this.breath = 1.08,
  });

  final double size;
  final OrbMotion motion;

  /// A ring that grows out of the orb and fades, calling for attention.
  final bool halo;

  /// How far the orb swells as it breathes.
  final double breath;

  @override
  State<AssistantOrb> createState() => _AssistantOrbState();
}

class _AssistantOrbState extends State<AssistantOrb>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AssistantOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    _still =
        widget.motion == OrbMotion.still ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (_still) {
      if (_ticker.isActive) _ticker.stop();
      _time.value = 0;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    _time.value = elapsed.inMicroseconds / 1e6;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _OrbPainter(
            time: _time,
            motion: _still ? OrbMotion.still : widget.motion,
            halo: widget.halo && !_still,
            breath: widget.breath,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.time,
    required this.motion,
    required this.halo,
    required this.breath,
    required this.dark,
  }) : super(repaint: time);

  final ValueNotifier<double> time;
  final OrbMotion motion;
  final bool halo;
  final double breath;
  final bool dark;

  static const _fill = [
    Color(0xFFFFF7F6),
    Color(0xFFFFE1DF),
    Color(0xFFFFC3C0),
    Color(0xFFF2958F),
  ];

  static double _wave(double t, double period) =>
      (1 - math.cos(2 * math.pi * (t % period) / period)) / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final thinking = motion == OrbMotion.thinking;
    final moving = motion != OrbMotion.still;

    if (halo) {
      const period = 2.8;
      final p = (t % period) / period;
      final grow = Curves.easeOut.transform(p);
      canvas.drawCircle(
        center,
        radius * (.85 + .95 * grow),
        Paint()
          ..color = const Color(0xFFC63C33).withValues(alpha: .32 * (1 - p)),
      );
    }

    final swell = moving
        ? 1 + (breath - 1) * _wave(t, thinking ? 1.4 : 3.6)
        : 1.0;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(swell);

    // A soft glow under the sphere.
    canvas.drawCircle(
      Offset(0, radius * .14),
      radius * .92,
      Paint()
        ..color = const Color(0xFFC63C33).withValues(alpha: dark ? .35 : .26)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .35),
    );

    final orb = Rect.fromCircle(center: Offset.zero, radius: radius);
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.28, -.4),
          radius: .95,
          colors: _fill,
          stops: [0, .34, .68, 1],
        ).createShader(orb),
    );

    // The light that turns inside it.
    canvas.save();
    canvas.clipPath(Path()..addOval(orb));
    final angle = moving ? 2 * math.pi * (t % 5.2) / 5.2 : .6;
    canvas.drawCircle(
      Offset.zero,
      radius * 1.3,
      Paint()
        ..shader =
            SweepGradient(
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: .55),
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0, 60 / 360, 140 / 360, 1],
              transform: GradientRotation(angle),
            ).createShader(
              Rect.fromCircle(center: Offset.zero, radius: radius * 1.3),
            ),
    );
    canvas.restore();
    canvas.restore();

    if (thinking) {
      // A dashed ring turning around it.
      final ring = radius + 4;
      final turn = 2 * math.pi * (t % 2.4) / 2.4;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFC63C33).withValues(alpha: .45);
      const dashes = 9;
      const gap = .42;
      for (var i = 0; i < dashes; i++) {
        final start = turn + i * 2 * math.pi / dashes;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: ring),
          start,
          2 * math.pi / dashes * (1 - gap),
          false,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_OrbPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.halo != halo ||
      oldDelegate.breath != breath ||
      oldDelegate.dark != dark;
}

/// Duit's D, with the assistant's orb settling into its corner: the face of
/// the chat before anything is asked.
class AssistantMark extends StatefulWidget {
  const AssistantMark({super.key, this.animate = true});

  final bool animate;

  @override
  State<AssistantMark> createState() => _AssistantMarkState();
}

class _AssistantMarkState extends State<AssistantMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _entry.forward();
    } else {
      _entry.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AssistantMotion.reduced(context)) _entry.value = 1;
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mark = CurvedAnimation(
      parent: _entry,
      curve: const Interval(0, .7, curve: AssistantMotion.arrive),
    );
    final dot = CurvedAnimation(
      parent: _entry,
      curve: const Interval(.3, 1, curve: Cubic(.2, .9, .25, 1.2)),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: 104,
        height: 100,
        child: AnimatedBuilder(
          animation: _entry,
          builder: (context, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: Opacity(
                  opacity: mark.value.clamp(0.0, 1.0),
                  child: Transform.rotate(
                    angle: -8 * math.pi / 180 * (1 - mark.value),
                    child: Transform.scale(
                      scale: .72 + .28 * mark.value,
                      child: const CustomPaint(
                        size: Size(88, 84),
                        painter: _DPainter(),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 58 + (-26 * (1 - dot.value)),
                top: 54 + (-22 * (1 - dot.value)),
                child: Opacity(
                  opacity: dot.value.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: .2 + .8 * dot.value,
                    child: const AssistantOrb(size: 30, halo: true),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DPainter extends CustomPainter {
  const _DPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 744, size.height / 712);
    final path = Path()
      ..moveTo(56, 0)
      ..lineTo(316, 0)
      ..arcToPoint(const Offset(316, 688), radius: const Radius.circular(344))
      ..lineTo(70, 688)
      ..arcToPoint(const Offset(0, 618), radius: const Radius.circular(70))
      ..lineTo(0, 56)
      ..arcToPoint(const Offset(56, 0), radius: const Radius.circular(56))
      ..close();
    final bounds = const Rect.fromLTWH(0, 0, 744, 712);
    canvas.drawShadow(path, const Color(0xFF8E1C18), 18, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.3, -.35),
          radius: .9,
          colors: [Color(0xFFC63C33), Color(0xFFC63C33), Color(0xFF8E1C18)],
          stops: [0, .58, 1],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DPainter oldDelegate) => false;
}
