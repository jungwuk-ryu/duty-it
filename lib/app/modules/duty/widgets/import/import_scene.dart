import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// What somebody has now turning into one month of the calendar: captures of
/// three different calendars, or a row of the ward's roster.
class ImportScene extends StatelessWidget {
  const ImportScene({super.key, required this.month, this.isRoster = false});

  /// Shown with its real days.
  final DateTime month;
  final bool isRoster;

  /// A month like many, a letter for each day.
  static const _duties = 'DDEENNOODDEOONNOODDDEEOONNOODDE';

  static const _kinds = {
    'D': DutyKind.day,
    'E': DutyKind.evening,
    'N': DutyKind.night,
    'O': DutyKind.off,
  };

  static DutyKind _kindOn(int day) => _kinds[_duties[day % _duties.length]]!;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Container(
        height: 164,
        decoration: BoxDecoration(
          color: colors.subtleSurface,
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        // On the narrowest screens it gets smaller as a whole.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            spacing: 14,
            children: [
              SizedBox(
                width: 156,
                height: 164,
                child: isRoster
                    ? const _Roster()
                    : Stack(
                        alignment: Alignment.center,
                        children: [
                          for (final (place, look) in _Look.values.indexed)
                            Transform.translate(
                              offset: Offset(
                                (place - 1) * 34,
                                (place - 1).abs() * 4,
                              ),
                              child: Transform.rotate(
                                angle: (place - 1) * .14 - .01,
                                child: _Capture(month: month, look: look),
                              ),
                            ),
                        ],
                      ),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.text,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: colors.canvas,
                ),
              ),
              _Month(month: month),
            ],
          ),
        ),
      ),
    );
  }
}

/// How the calendars people use show a duty.
enum _Look { pills, letters, circles }

/// A small capture, light like most of them.
class _Capture extends StatelessWidget {
  const _Capture({required this.month, required this.look});

  final DateTime month;
  final _Look look;

  @override
  Widget build(BuildContext context) => Container(
    width: 78,
    height: 116,
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(9),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2E141C28),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: CustomPaint(painter: _CapturePainter(month, look)),
  );
}

class _CapturePainter extends CustomPainter {
  const _CapturePainter(this.month, this.look);

  final DateTime month;
  final _Look look;

  static const _ink = Color(0xFF9AA1AD);

  Color _colorOf(DutyKind kind) => switch ((look, kind)) {
    (_Look.pills, DutyKind.day) => const Color(0xFFA9CBF5),
    (_Look.pills, DutyKind.evening) => const Color(0xFFCDB9F3),
    (_Look.pills, DutyKind.night) => const Color(0xFF454B63),
    (_Look.pills, _) => const Color(0xFFF7C1CF),
    (_Look.letters, DutyKind.day) => const Color(0xFFE59A2C),
    (_Look.letters, DutyKind.evening) => const Color(0xFF3F9E72),
    (_Look.letters, DutyKind.night) => const Color(0xFF4059C8),
    (_Look.letters, _) => const Color(0xFFD9504F),
    (_Look.circles, DutyKind.day) => const Color(0xFFFFD36A),
    (_Look.circles, DutyKind.evening) => const Color(0xFFFF9E8A),
    (_Look.circles, DutyKind.night) => const Color(0xFF7A78D8),
    (_Look.circles, _) => const Color(0xFFBFE3D2),
  };

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 6.0;
    final paint = Paint()..color = const Color(0xFF3B4250);
    RRect bar(double x, double y, double width, double height) =>
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          Radius.circular(height / 2),
        );
    canvas.drawRRect(bar(margin + 1, 9, 24, 4), paint);
    final lead = month.weekday % 7;
    final days = DutyRoster.daysIn(month);
    final column = (size.width - margin * 2) / 7;
    final rows = (lead + days + 6) ~/ 7;
    final row = (size.height - 26) / rows;
    for (var day = 0; day < days; day++) {
      final x = margin + (lead + day) % 7 * column;
      final y = 21 + (lead + day) ~/ 7 * row;
      canvas.drawRRect(
        bar(x + column / 2 - 1.5, y, 3, 1.6),
        paint..color = _ink,
      );
      paint.color = _colorOf(ImportScene._kindOn(day));
      final center = Offset(x + column / 2, y + 7.5);
      switch (look) {
        case _Look.pills:
          canvas.drawRRect(bar(x + .8, y + 4.6, column - 1.6, 5.4), paint);
        case _Look.letters:
          canvas.drawRRect(bar(center.dx - 1.6, center.dy - 3, 3.2, 6), paint);
        case _Look.circles:
          canvas.drawCircle(center, 3.6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CapturePainter oldDelegate) =>
      month != oldDelegate.month || look != oldDelegate.look;
}

/// A ward's roster on paper, with one row of it lifted out.
class _Roster extends StatelessWidget {
  const _Roster();

  @override
  Widget build(BuildContext context) => Center(
    child: Transform.rotate(
      angle: -.06,
      child: Container(
        width: 136,
        height: 112,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2E141C28),
              blurRadius: 16,
              offset: Offset(0, 7),
            ),
          ],
        ),
        child: CustomPaint(painter: _RosterPainter(DutyColors.of(context))),
      ),
    ),
  );
}

class _RosterPainter extends CustomPainter {
  const _RosterPainter(this.colors);

  final DutyColors colors;

  static const _rows = 7;
  static const _days = 10;

  /// The one that is lifted out.
  static const _own = 3;

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 9.0;
    const names = 24.0;
    final row = (size.height - margin * 2 - 8) / _rows;
    final day = (size.width - margin * 2 - names) / _days;
    Rect rowAt(int index) => Rect.fromLTWH(
      margin,
      margin + 8 + index * row,
      size.width - margin * 2,
      row,
    );
    final ink = Paint()..color = const Color(0xFFC9CED8);
    void bar(Offset center, double width, double height, Paint paint) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: width, height: height),
            Radius.circular(height / 2),
          ),
          paint,
        );
    for (var at = 0; at < _days; at++) {
      final x = margin + names + (at + .5) * day;
      bar(Offset(x, margin + 2), 4, 2, ink);
    }
    final line = Paint()
      ..color = const Color(0xFFE3E6EC)
      ..strokeWidth = .8;
    for (var index = 0; index < _rows; index++) {
      final area = rowAt(index);
      canvas.drawLine(area.topLeft, area.topRight, line);
      if (index == _own) continue;
      bar(Offset(margin + 9, area.center.dy), 15 + index % 3 * 2, 3, ink);
      for (var at = 0; at < _days; at++) {
        bar(
          Offset(margin + names + (at + .5) * day, area.center.dy),
          day * .52,
          3.4,
          line,
        );
      }
    }

    final own = rowAt(_own).inflate(4);
    final strip = RRect.fromRectAndRadius(own, const Radius.circular(6));
    canvas
      ..drawShadow(Path()..addRRect(strip), const Color(0xFF141C28), 4, false)
      ..drawRRect(strip, Paint()..color = AppColors.white)
      ..drawRRect(
        strip,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.main,
      );
    bar(
      Offset(margin + 10, own.center.dy),
      17,
      4,
      Paint()..color = const Color(0xFF3B4250),
    );
    for (var at = 0; at < _days; at++) {
      final cell = Rect.fromCenter(
        center: Offset(margin + names + (at + .5) * day, own.center.dy),
        width: day - 1.6,
        height: row - 1,
      );
      final tone = colors.toneOf(ImportScene._kindOn(at));
      canvas.drawRRect(
        RRect.fromRectAndRadius(cell, const Radius.circular(2.6)),
        Paint()..shader = tone.fill.createShader(cell),
      );
    }
  }

  @override
  bool shouldRepaint(_RosterPainter oldDelegate) =>
      colors != oldDelegate.colors;
}

/// The month in the calendar, filling up day by day once.
class _Month extends StatelessWidget {
  const _Month({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 122,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 13),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: colors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14141C28),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 7,
        children: [
          Text(
            '${month.month}월',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: colors.text,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: -.3,
              height: 1.3,
            ),
          ),
          TweenAnimationBuilder(
            tween: Tween<double>(begin: 0, end: 1),
            duration: DuoMotion.durationOf(context) == Duration.zero
                ? Duration.zero
                : const Duration(milliseconds: 1400),
            builder: (context, progress, _) => CustomPaint(
              size: Size(double.infinity, _MonthPainter.heightOf(month)),
              painter: _MonthPainter(month, DutyColors.of(context), progress),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthPainter extends CustomPainter {
  const _MonthPainter(this.month, this.colors, this.progress);

  final DateTime month;
  final DutyColors colors;
  final double progress;

  static const _cell = 11.0;
  static const _gap = 3.0;

  static double heightOf(DateTime month) {
    final rows = (month.weekday % 7 + DutyRoster.daysIn(month) + 6) ~/ 7;
    return rows * (_cell + _gap) - _gap;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lead = month.weekday % 7;
    final days = DutyRoster.daysIn(month);
    final step = (size.width + _gap) / 7;
    for (var day = 0; day < days; day++) {
      final t = ((progress - .25 - .55 * day / days) / .2).clamp(0.0, 1.0);
      final area = Rect.fromLTWH(
        (lead + day) % 7 * step,
        (lead + day) ~/ 7 * (_cell + _gap),
        step - _gap,
        _cell,
      );
      final tone = colors.toneOf(ImportScene._kindOn(day));
      if (t < 1) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(area.deflate(.5), const Radius.circular(3.5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = colors.outline,
        );
      }
      if (t == 0) continue;
      final shown = Rect.fromCenter(
        center: area.center,
        width: area.width * math.min(1, .4 + .6 * Curves.easeOut.transform(t)),
        height:
            area.height * math.min(1, .4 + .6 * Curves.easeOut.transform(t)),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(shown, const Radius.circular(4)),
        Paint()..shader = tone.fill.createShader(shown),
      );
    }
  }

  @override
  bool shouldRepaint(_MonthPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      colors != oldDelegate.colors ||
      month != oldDelegate.month;
}
