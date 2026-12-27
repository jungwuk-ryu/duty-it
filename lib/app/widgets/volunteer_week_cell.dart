import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:flutter/material.dart';

/// The week of a volunteer program: a mark for each day from Monday on, tall
/// for those it runs on and in color where someone is free, over the same in
/// words. A program of a single day has its date instead.
class VolunteerWeekCell extends StatelessWidget {
  const VolunteerWeekCell({
    super.key,
    required this.listing,
    this.freeTime = const VolunteerFreeTime(),
  });

  final VolunteerListing listing;
  final VolunteerFreeTime freeTime;

  static const double _width = 75;
  static const double _height = 23;

  /// It grows with the text up to here, so the days stay side by side.
  static const double _maxScale = 2;

  static double widthOf(BuildContext context) =>
      MediaQuery.textScalerOf(context)
          .clamp(maxScaleFactor: _maxScale)
          .scale(_width);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scale = widthOf(context) / _width;
    final matching = listing.matching(freeTime);
    final isClosed = listing.isClosed;
    final onlyDay = listing.onlyDay;
    final known = [
      if (onlyDay == null)
        ?VolunteerText.days(listing.weekdays)
      else
        '${Weekday.of(onlyDay).shortName}요일',
      if (VolunteerText.times(listing.timeSlots) case final times?)
        AppUtils.keepWhole(times),
    ].join(' ');
    // The hours only for someone who asks for them, and neither once it is
    // too late to apply.
    final unknown = [
      if (!isClosed) ...[
        if (listing.weekdays.isEmpty) '요일',
        if (freeTime.asksTime && listing.timeSlots.isEmpty) '시간',
      ],
    ].join('·');

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxScale,
      child: SizedBox(
        width: widthOf(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 5,
          children: [
            SizedBox(
              height: _height * scale,
              child: onlyDay == null
                  ? CustomPaint(
                      painter: _WeekPainter(
                        days: listing.weekdays,
                        matching: matching,
                        // The rest steps back from the days that match.
                        ink: isClosed || matching.isNotEmpty
                            ? colors.disabled
                            : colors.icon,
                        accent: colors.accent,
                        rest: colors.disabled,
                      ),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        VolunteerListing.dateOf(onlyDay),
                        style: TextStyle(
                          color: isClosed
                              ? colors.muted
                              : matching.isEmpty
                              ? colors.text
                              : colors.accent,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.4,
                          height: 1.2,
                        ),
                      ),
                    ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: known),
                  if (unknown.isNotEmpty)
                    TextSpan(
                      // On a line of its own: "매일 시간 확인" would be a chore.
                      text: '${known.isEmpty ? '' : '\n'}$unknown 확인',
                      style: TextStyle(
                        color: colors.muted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
              style: TextStyle(
                color: isClosed ? colors.muted : colors.secondaryText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: -.2,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekPainter extends CustomPainter {
  const _WeekPainter({
    required this.days,
    required this.matching,
    required this.ink,
    required this.accent,
    required this.rest,
  });

  final Set<Weekday> days;
  final Set<Weekday> matching;
  final Color ink;
  final Color accent;
  final Color rest;

  /// How much farther the weekend is from the days before it, in marks.
  static const _weekendGap = .55;
  static const _markWidth = .62;

  @override
  void paint(Canvas canvas, Size size) {
    final pitch =
        size.width / (Weekday.values.length - 1 + _weekendGap + _markWidth);
    final width = pitch * _markWidth;
    for (final day in Weekday.values) {
      final isOn = days.contains(day);
      final left = pitch * (day.index + (day.isWeekend ? _weekendGap : 0));
      final height = isOn ? size.height : width * .8;
      final side = isOn ? width : width * .8;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(left + width / 2, size.height / 2),
            width: side,
            height: height,
          ),
          Radius.circular(math.min(side, height) / 2),
        ),
        Paint()
          ..color = !isOn
              ? rest
              : matching.contains(day)
              ? accent
              : ink,
      );
    }
  }

  @override
  bool shouldRepaint(_WeekPainter oldDelegate) => true;
}
