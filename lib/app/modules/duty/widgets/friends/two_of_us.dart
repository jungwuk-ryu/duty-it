import 'dart:math';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:flutter/material.dart';

/// A new friend and me, coming together over the next day we both have time.
class TwoOfUs extends StatelessWidget {
  const TwoOfUs({super.key, required this.name, required this.day});

  final String name;

  /// Null while none is known.
  final DateTime? day;

  static const _size = Size(300, 134);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final day = this.day;
    Widget at(double x, double width, List<Widget> children) => Positioned(
      left: x - width / 2,
      width: width,
      top: 0,
      bottom: 0,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: children,
      ),
    );
    Widget text(String text, double size, Color color) => Text(
      text,
      maxLines: 1,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: -.03 * size,
        height: 1.2,
      ),
    );
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: TweenAnimationBuilder(
            tween: Tween<double>(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, come, _) {
              final apart = (1 - come) * 74;
              return SizedBox.fromSize(
                size: _size,
                child: CustomPaint(
                  painter: _CirclesPainter(
                    mine: (AppColors.main, AppColors.main),
                    theirs: FriendFace.toneOf(name),
                    lens: colors.surface,
                    apart: apart,
                  ),
                  child: Stack(
                    children: [
                      at(80 - apart, 60, [text('나', 20, Colors.white)]),
                      at(220 + apart, 60, [
                        text(FriendFace.shortOf(name), 20, Colors.white),
                      ]),
                      at(150, 54, [
                        Opacity(
                          opacity: max(0, come * 4 - 3),
                          child: Column(
                            children: day == null
                                ? [text('곧', 20, colors.text)]
                                : [
                                    text('${day.month}월', 12, colors.text),
                                    text('${day.day}', 28, colors.text),
                                    text(
                                      '${AppUtils.weekDay2Text(day.weekday)}요일',
                                      12,
                                      colors.text,
                                    ),
                                  ],
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CirclesPainter extends CustomPainter {
  const _CirclesPainter({
    required this.mine,
    required this.theirs,
    required this.lens,
    required this.apart,
  });

  final (Color, Color) mine;
  final (Color, Color) theirs;
  final Color lens;

  /// How far each still has to go.
  final double apart;

  static const _radius = 66.0;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final left = Rect.fromCircle(
      center: Offset(size.width / 2 - 38 - apart, middle),
      radius: _radius,
    );
    final right = Rect.fromCircle(
      center: Offset(size.width / 2 + 38 + apart, middle),
      radius: _radius,
    );
    for (final (circle, (top, bottom)) in [(left, mine), (right, theirs)]) {
      canvas.drawOval(
        circle,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.32, -.52),
            radius: .9,
            stops: const [0, .45, 1],
            colors: [Color.lerp(top, Colors.white, .42)!, top, bottom],
          ).createShader(circle),
      );
    }
    canvas.drawPath(
      Path.combine(
        PathOperation.intersect,
        Path()..addOval(left),
        Path()..addOval(right),
      ),
      Paint()..color = lens,
    );
  }

  @override
  bool shouldRepaint(_CirclesPainter oldDelegate) =>
      oldDelegate.apart != apart ||
      oldDelegate.lens != lens ||
      oldDelegate.theirs != theirs;
}
