import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:flutter/material.dart';

/// A month in one line, a stroke for each day in the color of its duty, so
/// that its rhythm shows at a glance. The rows under it say the same in words.
class MonthStrip extends StatelessWidget {
  const MonthStrip({
    super.key,
    required this.roster,
    required this.month,
    required this.today,
    this.picked,
  });

  final DutyRoster roster;
  final DateTime month;
  final DateTime today;

  /// Leaves only its days in full color.
  final DutyCount? picked;

  static const _mark = 8.0;
  static const _height = 36.0;

  @override
  Widget build(BuildContext context) {
    final days = DutyRoster.daysIn(month);
    final label = TextStyle(
      color: context.colors.muted,
      fontSize: 11,
      height: 1.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 5,
        children: [
          TweenAnimationBuilder(
            tween: Tween(end: picked == null ? 1.0 : .2),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            builder: (context, others, _) => CustomPaint(
              size: const Size.fromHeight(_height + _mark),
              painter: _StripPainter(
                roster: roster,
                month: month,
                today: today,
                picked: picked,
                others: others,
                duty: DutyColors.of(context),
                mark: AppColors.main,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('1일', style: label),
              Text('15일', style: label),
              Text('$days일', style: label),
            ],
          ),
        ],
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  const _StripPainter({
    required this.roster,
    required this.month,
    required this.today,
    required this.picked,
    required this.others,
    required this.duty,
    required this.mark,
  });

  final DutyRoster roster;
  final DateTime month;
  final DateTime today;
  final DutyCount? picked;
  final double others;
  final DutyColors duty;
  final Color mark;

  @override
  void paint(Canvas canvas, Size size) {
    final days = DutyRoster.daysIn(month);
    const gap = 2.0;
    final width = (size.width - gap * (days - 1)) / days;
    const top = MonthStrip._mark;
    for (final (index, day) in DutyRoster.daysOf(month).indexed) {
      final rect = Rect.fromLTRB(
        index * (width + gap),
        top,
        index * (width + gap) + width,
        size.height,
      );
      final shape = RRect.fromRectAndRadius(rect, const Radius.circular(3));
      if (day == today) {
        canvas.drawCircle(
          Offset(rect.center.dx, 2.5),
          2.5,
          Paint()..color = mark,
        );
      }
      final type = roster.typeOn(day);
      if (type == null || type.kind == DutyKind.unknown) {
        canvas.drawRRect(
          shape.deflate(.5),
          Paint()
            ..color = duty.outline
            ..style = PaintingStyle.stroke,
        );
        continue;
      }
      final tone = duty.toneOf(type.kind);
      final gradient = roster.isRecovery(day)
          // The night runs into it, as on the calendar.
          ? LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [duty.night.bottom, tone.bottom],
              stops: const [0, .6],
            )
          : tone.fill;
      final strength = picked == null || picked!.holds(type) ? 1.0 : others;
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = gradient.createShader(rect)
          // A shader is painted with the strength of the color beside it.
          ..color = Color.fromRGBO(0, 0, 0, strength),
      );
    }
  }

  @override
  bool shouldRepaint(_StripPainter oldDelegate) =>
      roster != oldDelegate.roster ||
      month != oldDelegate.month ||
      today != oldDelegate.today ||
      picked != oldDelegate.picked ||
      others != oldDelegate.others ||
      duty != oldDelegate.duty;
}
