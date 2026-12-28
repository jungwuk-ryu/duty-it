import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:flutter/material.dart';

/// The roster widget as it will look at home, with the person's own duties.
class DutyWidgetPreview extends StatelessWidget {
  const DutyWidgetPreview({
    super.key,
    required this.roster,
    this.timing = const DutyTiming(),
    this.size = HomeWidgetSize.small,
    this.now,
  });

  final DutyRoster roster;
  final DutyTiming timing;
  final HomeWidgetSize size;

  /// Now by Korea's wall clock.
  final DateTime? now;

  static const _width = 320.0;
  static const _padding = EdgeInsets.fromLTRB(11, 13, 11, 8);

  @override
  Widget build(BuildContext context) {
    final now = this.now ?? DateTime.now().toUtc().seoulWallTime;
    final shown = WidgetDuty.forHomeScreen(roster);
    final card = WidgetDuty.cardAt(now, shown, timing: timing);
    final today = AppUtils.calendarDay(now);
    return switch (size) {
      HomeWidgetSize.small => _NextDuty(card: card, now: now),
      HomeWidgetSize.medium => _twoWeeks(context, shown, card, today),
      HomeWidgetSize.large => HomeWidgetSurface(
        width: _width,
        height: 336,
        padding: _padding,
        child: _month(context, shown, today),
      ),
    };
  }

  Widget _twoWeeks(
    BuildContext context,
    DutyRoster roster,
    WidgetDutyCard card,
    DateTime today,
  ) {
    const height = 152.0;
    final sunday = DutyRoster.dayAfter(today, -(today.weekday % 7));
    final last = DutyRoster.dayAfter(sunday, 13);
    if (!_hasDuties(roster, sunday, last)) {
      return HomeWidgetSurface(
        width: _width,
        height: height,
        child: HomeWidgetNotice(
          header: HomeWidgetKind.duty.displayName,
          title: card.title,
          text: card.detail,
        ),
      );
    }
    final free = [
      for (var ahead = 1; ahead <= 14; ahead++)
        DutyRoster.dayAfter(today, ahead),
    ].where((day) => roster.isOff(day) && !roster.isRecovery(day)).firstOrNull;
    return HomeWidgetSurface(
      width: _width,
      height: height,
      padding: _padding,
      child: Column(
        children: [
          _heading(
            context,
            title: today.month == last.month
                ? '${today.month}월'
                : '${today.month}월–${last.month}월',
            titleSize: 15,
            note: free == null
                ? ''
                : '다음 쉬는 날 ${free.month == today.month ? '' : '${free.month}월 '}'
                      '${free.day}일',
          ),
          const SizedBox(height: 4),
          for (final start in [sunday, DutyRoster.dayAfter(sunday, 7)])
            Expanded(
              child: _Week(
                roster: roster,
                start: start,
                today: today,
                isFaded: (day) => day.isBefore(today),
              ),
            ),
        ],
      ),
    );
  }

  static bool _hasDuties(DutyRoster roster, DateTime first, DateTime last) {
    for (var day = first; !day.isAfter(last); day = DutyRoster.dayAfter(day)) {
      if (roster.typeOn(day) != null) return true;
    }
    return false;
  }

  Widget _month(BuildContext context, DutyRoster roster, DateTime today) {
    final month = DateTime.utc(today.year, today.month);
    final duty = DutyColors.of(context);
    final weeks = Column(
      children: [
        for (final start in dutyWeeksOf(month))
          Expanded(
            child: _Week(
              roster: roster,
              start: start,
              today: today,
              isFaded: (day) => day.month != month.month,
            ),
          ),
      ],
    );
    return Column(
      children: [
        _heading(
          context,
          title: '${month.month}월',
          titleSize: 20,
          note: WidgetDuty.noteOn(month, roster) ?? '',
          turns: true,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (index, name) in '일월화수목금토'.split('').indexed)
              Expanded(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: switch (index) {
                      0 => duty.sunday,
                      6 => duty.saturday,
                      _ => context.colors.muted,
                    },
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child:
              _hasDuties(
                roster,
                month,
                DateTime.utc(month.year, month.month + 1, 0),
              )
              ? weeks
              : _empty(context, month, weeks),
        ),
      ],
    );
  }

  /// The dates give way to the words in the middle of them.
  static Widget _empty(BuildContext context, DateTime month, Widget weeks) =>
      Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  for (final opacity in [.45, .0, .0, .45])
                    Colors.black.withValues(alpha: opacity),
                ],
                stops: const [0, .3, .7, 1],
              ).createShader(bounds),
              child: weeks,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${month.month}월 근무표가 아직 없어요',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: AppColors.main,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  widthFactor: 1,
                  child: Text(
                    '근무표 넣기',
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );

  Widget _heading(
    BuildContext context, {
    required String title,
    required double titleSize,
    required String note,
    bool turns = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: context.colors.text,
              fontSize: titleSize,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
        ),
        Text(
          note,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (turns)
          for (final icon in [
            Icons.chevron_left_rounded,
            Icons.chevron_right_rounded,
          ])
            Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                color: context.colors.mutedSurface,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: context.colors.text),
            ),
      ],
    ),
  );
}

/// The smallest one: what comes next, under the sky of the hour.
class _NextDuty extends StatelessWidget {
  const _NextDuty({required this.card, required this.now});

  final WidgetDutyCard card;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final sky = DutySky.at(now);
    TextStyle style(double size, FontWeight weight, {double opacity = 1}) =>
        TextStyle(
          color: sky.ink.withValues(alpha: opacity),
          fontSize: size,
          fontWeight: weight,
          letterSpacing: size > 14 ? -.4 : 0,
          height: 1.3,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    final to = card.to;
    return HomeWidgetSurface(
      width: ScheduleWidgetPreview.size,
      height: ScheduleWidgetPreview.size,
      background: CustomPaint(painter: _SkyPainter(sky)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fitted(Text(card.title, style: style(17, FontWeight.w800))),
          const SizedBox(height: 2),
          _fitted(
            Text(card.detail, style: style(13, FontWeight.w600, opacity: .86)),
          ),
          if (to != null) ...[
            const SizedBox(height: 9),
            _fitted(
              Text(
                [
                  for (final (count, unit) in DutyWords.countdown(
                    to.difference(now).inMinutes,
                  ))
                    '$count$unit',
                ].join(' '),
                style: style(25, FontWeight.w800),
              ),
            ),
            Text(card.label!, style: style(12, FontWeight.w600, opacity: .86)),
          ],
        ],
      ),
    );
  }

  /// A long title gets smaller before it is cut.
  static Widget _fitted(Widget child) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: child,
  );
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.sky);

  final DutySky sky;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas
      ..clipRect(bounds)
      ..drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: sky.colors,
            stops: const [0, .6, 1],
          ).createShader(bounds),
      );
    final side = size.shortestSide;
    final orb = Rect.fromLTWH(
      size.width - side * .43,
      size.height - side * .355,
      side * .66,
      side * .66,
    );
    canvas.drawOval(
      orb,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.3, -.42),
          radius: .77,
          colors: sky.isLight
              ? const [Color(0xFFFFF6D8), Color(0xFFFFC95C), Color(0xFFF09A2B)]
              : const [Color(0xFFFFFFFF), Color(0xFFD9DEF2), Color(0xFFA3ACCF)],
          stops: [0, if (sky.isLight) .46 else .5, 1],
        ).createShader(orb),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) => sky != oldDelegate.sky;
}

/// Seven days with their duties, days alike in one bar.
class _Week extends StatelessWidget {
  const _Week({
    required this.roster,
    required this.start,
    required this.today,
    required this.isFaded,
  });

  final DutyRoster roster;

  /// Its Sunday.
  final DateTime start;
  final DateTime today;
  final bool Function(DateTime day) isFaded;

  static const _dateHeight = 16.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth / 7;
      final barHeight = (constraints.maxHeight * .43).clamp(14.0, 28.0);
      return Stack(
        children: [
          for (final (first, last, type) in _bars())
            Positioned(
              left: first * width + 1.5,
              width: (last - first + 1) * width - 3,
              top: _dateHeight + 1,
              height: barHeight,
              child: Opacity(
                opacity: isFaded(_day(first)) ? .4 : 1,
                child: DutyFill(kind: type.kind, radius: barHeight / 2),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < 7; index++)
                Expanded(child: _cell(context, _day(index), barHeight)),
            ],
          ),
        ],
      );
    },
  );

  DateTime _day(int index) => DutyRoster.dayAfter(start, index);

  Iterable<(int, int, DutyType)> _bars() sync* {
    var first = 0;
    while (first < 7) {
      final type = roster.typeOn(_day(first));
      var last = first;
      while (type != null &&
          last < 6 &&
          roster.typeOn(_day(last + 1))?.id == type.id &&
          isFaded(_day(last + 1)) == isFaded(_day(first))) {
        last++;
      }
      if (type != null) yield (first, last, type);
      first = last + 1;
    }
  }

  Widget _cell(BuildContext context, DateTime day, double barHeight) {
    final duty = DutyColors.of(context);
    final type = roster.typeOn(day);
    final isToday = day == today;
    final isRed =
        day.weekday == DateTime.sunday || KoreanHolidays.isHoliday(day);
    return Opacity(
      opacity: isFaded(day) ? .45 : 1,
      child: Column(
        children: [
          Container(
            height: _dateHeight,
            constraints: const BoxConstraints(minWidth: 21),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: isToday
                ? BoxDecoration(
                    color: AppColors.main,
                    borderRadius: BorderRadius.circular(_dateHeight / 2),
                  )
                : null,
            child: Center(
              widthFactor: 1,
              child: Text(
                '${day.day}',
                style: TextStyle(
                  color: isToday
                      ? AppColors.white
                      : isRed
                      ? duty.sunday
                      : day.weekday == DateTime.saturday
                      ? duty.saturday
                      : context.colors.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
          ),
          const SizedBox(height: 1),
          SizedBox(
            height: barHeight,
            child: type == null
                ? null
                : Center(child: DutyLetterText(type, size: barHeight * .6)),
          ),
        ],
      ),
    );
  }
}
