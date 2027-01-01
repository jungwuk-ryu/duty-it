import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/widget_together.dart';
import 'package:flutter/material.dart';

/// The widget of the next day off with friends as it will look at home.
class TogetherWidgetPreview extends StatelessWidget {
  const TogetherWidgetPreview({
    super.key,
    required this.together,
    this.hidesNames = false,
    this.now,
  });

  static const size = 156.0;

  final WidgetTogether together;
  final bool hidesNames;

  /// Now by Korea's wall clock.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final now = this.now ?? DateTime.now().toUtc().seoulWallTime;
    final day = together.next(now);
    final title = day?.heading(now) ?? together.title;
    final text = day?.text(hidesNames: hidesNames) ?? together.text;
    final friend = day?.names.first ?? together.friend;
    return HomeWidgetSurface(
      width: size,
      height: size,
      padding: friend == null
          ? const EdgeInsets.all(15)
          : const EdgeInsets.fromLTRB(13, 14, 13, 12),
      child: friend == null
          ? HomeWidgetNotice(
              header: HomeWidgetKind.together.displayName,
              title: title,
              text: AppUtils.keepWords(text),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: SizedBox(
                    width: 122,
                    height: 66,
                    child: CustomPaint(
                      painter: _BallsPainter(WidgetTogether.colorsWith(friend)),
                      child: Center(
                        child: Text(
                          '${day?.day.day ?? ''}',
                          style: const TextStyle(
                            color: Color(0xFF1A1C22),
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.9,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  AppUtils.keepWords(title),
                  style: TextStyle(
                    color: context.colors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.3,
                  ),
                ),
                Text(
                  AppUtils.keepWords(text),
                  maxLines: day == null ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.colors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.2,
                    height: 1.3,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Mine over theirs, with the day where they meet left white.
class _BallsPainter extends CustomPainter {
  const _BallsPainter(this.colors);

  final TogetherColors colors;

  /// Of the drawing it stands for: 142 by 76, one ball 40 beside the other.
  static const _extent = 142.0;
  static const _radius = 38.0;
  static const _apart = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _extent);
    const left = Offset((_extent - _apart) / 2, _radius);
    const right = Offset((_extent + _apart) / 2, _radius);
    final balls = [
      for (final (center, (light, dark)) in [
        (left, colors.mine),
        (right, colors.theirs),
      ])
        (Rect.fromCircle(center: center, radius: _radius), light, dark),
    ];
    for (final (circle, light, dark) in balls) {
      canvas.drawOval(
        circle,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.32, -.52),
            radius: .9,
            colors: [Color.lerp(light, Colors.white, .42)!, light, dark],
            stops: const [0, .45, 1],
          ).createShader(circle),
      );
    }
    canvas.drawPath(
      Path.combine(
        PathOperation.intersect,
        Path()..addOval(balls.first.$1),
        Path()..addOval(balls.last.$1),
      ),
      Paint()..color = Colors.white.withValues(alpha: .94),
    );
  }

  @override
  bool shouldRepaint(_BallsPainter old) => old.colors != colors;
}
