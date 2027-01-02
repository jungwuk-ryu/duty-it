import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// Small lights that come and go all over what is under them, for as long as
/// the phone looks at it.
class Glints extends StatefulWidget {
  const Glints({super.key});

  @override
  State<Glints> createState() => _GlintsState();
}

class _GlintsState extends State<Glints> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DuoMotion.durationOf(context) == Duration.zero) {
      _time.value = .4;
      _time.stop();
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: _GlintsPainter(_time)),
  );
}

typedef _Glint = ({double x, double y, double size, double from});

class _GlintsPainter extends CustomPainter {
  _GlintsPainter(this.time) : super(repaint: time);

  final Animation<double> time;

  static const _count = 15;

  /// How much of a round each of them is seen for.
  static const _life = .42;

  /// Evenly all over, and never two beside each other at once.
  static final _glints = <_Glint>[
    for (var i = 1; i <= _count; i++)
      (
        x: .08 + .84 * _halton(i, 2),
        y: .08 + .84 * _halton(i, 3),
        size: .034 + .04 * _halton(i, 5),
        from: _halton(i, 7),
      ),
  ];

  static double _halton(int index, int base) {
    var (left, part, sum) = (index, 1.0, 0.0);
    while (left > 0) {
      part /= base;
      sum += part * (left % base);
      left ~/= base;
    }
    return sum;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    for (final glint in _glints) {
      final age = (time.value - glint.from) % 1 / _life;
      if (age >= 1) continue;
      final light = math.pow(math.sin(age * math.pi), 2).toDouble();
      final center = Offset(glint.x * size.width, glint.y * size.height);
      final reach = glint.size * side * (.55 + .45 * light);
      canvas
        ..drawCircle(
          center,
          reach * .9,
          Paint()
            ..shader = RadialGradient(
              colors: [
                AppColors.white.withValues(alpha: .5 * light),
                AppColors.white.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: center, radius: reach * .9)),
        )
        ..drawPath(
          _star(center, reach),
          Paint()..color = AppColors.white.withValues(alpha: .95 * light),
        );
    }
  }

  /// With four points that run out thin.
  static Path _star(Offset center, double reach) {
    final path = Path()..moveTo(center.dx, center.dy - reach);
    for (var i = 1; i <= 4; i++) {
      final tip = center + Offset.fromDirection(math.pi * (i - 1) / 2, reach);
      path.quadraticBezierTo(center.dx, center.dy, tip.dx, tip.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_GlintsPainter oldDelegate) => oldDelegate.time != time;
}
