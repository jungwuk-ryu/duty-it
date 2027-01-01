import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_lines.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/fades_by_day.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/widget_paper_ground.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:duty_it/app/services/home_widget/widget_paper.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// The roster widget as it will look at home, with the person's own duties.
class DutyWidgetPreview extends StatelessWidget {
  const DutyWidgetPreview({
    super.key,
    required this.roster,
    this.timing = const DutyTiming(),
    this.size = HomeWidgetSize.small,
    this.under = const NothingUnderDuties(),
    this.decor,
    this.hidesNames = false,
    this.now,
  });

  final DutyRoster roster;
  final DutyTiming timing;
  final HomeWidgetSize size;

  /// What stands under the duties where there are weeks of them.
  final WidgetUnderDuties under;

  /// The calendar whose paper they lie on there, if any.
  final Decor? decor;
  final bool hidesNames;

  /// Now by Korea's wall clock.
  final DateTime? now;

  static const _width = 320.0;
  static const _padding = EdgeInsets.fromLTRB(11, 13, 11, 8);
  static const _monthHeight = 336.0;

  /// Of the month, over its weeks: its heading and the names of the days.
  static const _headHeight = 54.0;

  @override
  Widget build(BuildContext context) {
    final now = this.now ?? DateTime.now().toUtc().seoulWallTime;
    final shown = WidgetDuty.forHomeScreen(roster);
    final card = WidgetDuty.cardAt(now, shown, timing: timing);
    final today = AppUtils.calendarDay(now);
    if (size == HomeWidgetSize.small) return _NextDuty(card: card, now: now);
    final look = switch (decor) {
      final decor? => PaperLook.of(
        decor,
        month: today,
        isDark: Theme.of(context).brightness == Brightness.dark,
      ),
      null => null,
    };
    return Theme(
      data: look?.theme ?? Theme.of(context),
      child: Builder(
        builder: (context) => size == HomeWidgetSize.medium
            ? _twoWeeks(context, shown, card, today, look)
            : _wholeMonth(context, shown, today, look),
      ),
    );
  }

  Widget _wholeMonth(
    BuildContext context,
    DutyRoster roster,
    DateTime today,
    PaperLook? look,
  ) {
    final ground = look?.scene == null
        ? null
        : WidgetGround.under(
            weeks: dutyWeeksOf(DateTime.utc(today.year, today.month)).length,
            width: _width,
            height: _monthHeight - _padding.top - _headHeight,
          );
    return HomeWidgetSurface(
      width: _width,
      height: _monthHeight,
      padding: _padding.copyWith(bottom: ground?.heightAt(_width)),
      background: look == null ? null : WidgetPaperGround(look, ground: ground),
      child: _month(context, roster, today),
    );
  }

  Widget _twoWeeks(
    BuildContext context,
    DutyRoster roster,
    WidgetDutyCard card,
    DateTime today,
    PaperLook? look,
  ) {
    const height = 152.0;
    final ground = look == null ? null : WidgetPaperGround(look);
    final sunday = DutyRoster.dayAfter(today, -(today.weekday % 7));
    final last = DutyRoster.dayAfter(sunday, 13);
    if (!_hasDuties(roster, sunday, last)) {
      return HomeWidgetSurface(
        width: _width,
        height: height,
        background: ground,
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
    final note = switch (under) {
      FriendUnderDuties(:final name, :final types)
          when types.keys.any(
            (day) => !day.isBefore(sunday) && !day.isAfter(last),
          ) =>
        FriendUnderDuties.titleOf(name, hidesNames: hidesNames),
      _ when free == null => '',
      _ =>
        '다음 쉬는 날 ${free.month == today.month ? '' : '${free.month}월 '}'
            '${free.day}일',
    };
    return HomeWidgetSurface(
      width: _width,
      height: height,
      padding: _padding,
      background: ground,
      child: Column(
        children: [
          _heading(
            context,
            title: today.month == last.month
                ? '${today.month}월'
                : '${today.month}월–${last.month}월',
            titleSize: 15,
            note: note,
          ),
          const SizedBox(height: 4),
          for (final start in [sunday, DutyRoster.dayAfter(sunday, 7)])
            Expanded(
              child: _Week(
                roster: roster,
                start: start,
                today: today,
                isFaded: (day) => day.isBefore(today),
                under: _isUnder(sunday, last) ? under : null,
                hidesNames: hidesNames,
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

  /// Whether anything stands under the days from [first] to [last]. The duties
  /// get its room otherwise.
  bool _isUnder(DateTime first, DateTime last) => switch (under) {
    NothingUnderDuties() => false,
    EntriesUnderDuties(:final chips) => chips.any(
      (chip) => !chip.firstDay.isAfter(last) && !chip.lastDay.isBefore(first),
    ),
    FriendUnderDuties(:final types) => types.keys.any(
      (day) => !day.isBefore(first) && !day.isAfter(last),
    ),
  };

  Widget _month(BuildContext context, DutyRoster roster, DateTime today) {
    final month = DateTime.utc(today.year, today.month);
    final last = DateTime.utc(month.year, month.month + 1, 0);
    final hasDuties = _hasDuties(roster, month, last);
    final weeks = Column(
      children: [
        for (final start in dutyWeeksOf(month))
          Expanded(
            child: _Week(
              roster: roster,
              start: start,
              today: today,
              isFaded: (day) => day.month != month.month,
              under: hasDuties && _isUnder(month, last) ? under : null,
              hidesNames: hidesNames,
              isIn: (day) => day.month == month.month,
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
        _Weekdays(dutyWeeksOf(month).first),
        const SizedBox(height: 4),
        Expanded(child: hasDuties ? weeks : _empty(context, month, weeks)),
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

/// The next duty as it stays in the notification shade of an Android phone,
/// with the person's own duties. It opens as it does there.
class DutyNoticePreview extends StatefulWidget {
  const DutyNoticePreview({
    super.key,
    required this.roster,
    this.timing = const DutyTiming(),
    this.now,
  });

  final DutyRoster roster;
  final DutyTiming timing;

  /// Now by Korea's wall clock.
  final DateTime? now;

  @override
  State<DutyNoticePreview> createState() => _DutyNoticePreviewState();
}

class _DutyNoticePreviewState extends State<DutyNoticePreview> {
  static const _icon = 30.0;
  static const _gap = 12.0;

  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now().toUtc().seoulWallTime;
    final today = AppUtils.calendarDay(now);
    final roster = WidgetDuty.forHomeScreen(widget.roster);
    final notice = WidgetDuty.noticeAt(now, roster, timing: widget.timing);
    final opens = DutyWidgetPreview._hasDuties(
      roster,
      today,
      DutyRoster.dayAfter(today, 6),
    );
    final isOpen = _isOpen && opens;
    final card = HomeWidgetSurface(
      width: DutyWidgetPreview._width,
      height: null,
      label: '알림 미리보기',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(context, notice, isOpen: opens ? isOpen : null),
          AppAnimatedSize(
            child: isOpen
                ? Padding(
                    padding: const EdgeInsets.only(left: _icon + _gap),
                    child: _week(context, notice, roster, now, today),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
    if (!opens) return card;
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: isOpen,
        child: GestureDetector(
          onTap: () => setState(() => _isOpen = !_isOpen),
          child: card,
        ),
      ),
    );
  }

  static TextStyle _style(Color color, double size, FontWeight weight) =>
      TextStyle(
        color: color,
        fontSize: size,
        fontWeight: weight,
        height: 1.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// [isOpen] is null where there is nothing to open.
  Widget _head(
    BuildContext context,
    WidgetDutyNotice notice, {
    required bool? isOpen,
  }) {
    final colors = context.colors;
    return Row(
      children: [
        Container(
          width: _icon,
          height: _icon,
          padding: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            color: AppColors.main,
            shape: BoxShape.circle,
          ),
          child: Image.asset(Assets.icons.logo.path, color: AppColors.white),
        ),
        const SizedBox(width: _gap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                notice.title,
                style: _style(colors.text, 14, FontWeight.w700),
              ),
              Text(
                notice.text,
                style: _style(colors.secondaryText, 13, FontWeight.w500),
              ),
            ],
          ),
        ),
        if (notice.type case final type?) ...[
          const SizedBox(width: 8),
          // The system keeps the picture it got, whatever its look.
          Theme(data: AppTheme.light, child: DutyTile(type)),
        ],
        if (isOpen != null) ...[
          const SizedBox(width: 10),
          AnimatedRotation(
            turns: isOpen ? .5 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: colors.mutedSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: colors.text,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _week(
    BuildContext context,
    WidgetDutyNotice notice,
    DutyRoster roster,
    DateTime now,
    DateTime today,
  ) {
    final color = context.colors.secondaryText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice.label.isNotEmpty)
          Text.rich(
            TextSpan(
              text: notice.label,
              children: [
                if (notice.to case final to?)
                  TextSpan(
                    text:
                        ' ${[for (final (count, unit) in DutyWords.countdown(to.difference(now).inMinutes)) '$count$unit'].join(' ')}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
              ],
            ),
            style: _style(color, 13, FontWeight.w500),
          ),
        const SizedBox(height: 10),
        _Weekdays(today),
        const SizedBox(height: 1),
        SizedBox(
          height: 46,
          child: _Week(
            roster: roster,
            start: today,
            today: today,
            isFaded: (_) => false,
            under: null,
            hidesNames: false,
          ),
        ),
      ],
    );
  }
}

/// The names of seven days, from [start] on.
class _Weekdays extends StatelessWidget {
  const _Weekdays(this.start);

  final DateTime start;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Row(
      children: [
        for (var index = 0; index < 7; index++)
          if (DutyRoster.dayAfter(start, index).weekday case final weekday)
            Expanded(
              child: Text(
                AppUtils.weekDay2Text(weekday),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: switch (weekday) {
                    DateTime.sunday => duty.sunday,
                    DateTime.saturday => duty.saturday,
                    _ => context.colors.muted,
                  },
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ),
      ],
    );
  }
}

/// Seven days with their duties, days alike in one bar.
class _Week extends StatelessWidget {
  const _Week({
    required this.roster,
    required this.start,
    required this.today,
    required this.isFaded,
    required this.under,
    required this.hidesNames,
    this.isIn = _any,
  });

  static bool _any(DateTime day) => true;

  final DutyRoster roster;

  /// The first of its days.
  final DateTime start;
  final DateTime today;
  final bool Function(DateTime day) isFaded;

  /// What stands under the duties, if there is anything in sight.
  final WidgetUnderDuties? under;
  final bool hidesNames;

  /// Which days have something under them at all.
  final bool Function(DateTime day) isIn;

  static const _gap = 1.5;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth / 7;
      final height = constraints.maxHeight;
      final isLow = under != null && height < 48;
      final dateHeight = isLow ? 14.0 : 16.0;
      final lineHeight = isLow ? 12.0 : 13.0;
      // The bars give way to a line, but not for more than they can do without.
      final room = under == null
          ? 28.0
          : math.max(14.0, height - dateHeight - 1 - _gap - lineHeight);
      final barHeight = (height * .43).clamp(14.0, math.min<double>(28, room));
      final lineTop = dateHeight + 1 + barHeight + _gap;
      return Stack(
        children: [
          for (final (first, last, type) in _bars())
            Positioned(
              left: first * width,
              width: (last - first + 1) * width,
              top: dateHeight + 1,
              height: barHeight,
              child: FadesByDay(
                opacities: [
                  for (var index = first; index <= last; index++)
                    _opacityOn(_day(index)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: DutyFill(kind: type.kind, radius: barHeight / 2),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < 7; index++)
                Expanded(
                  child: _cell(context, _day(index), dateHeight, barHeight),
                ),
            ],
          ),
          ...?_lines(context, width, lineTop, lineHeight),
        ],
      );
    },
  );

  Iterable<Widget>? _lines(
    BuildContext context,
    double width,
    double top,
    double height,
  ) {
    final days = [for (var index = 0; index < 7; index++) _day(index)];
    switch (under) {
      case EntriesUnderDuties(:final chips):
        return nameLines(
          DutyWeekMarks.of(
            chips,
            weekStart: start,
            rows: 1,
            firstColumn: days.indexWhere(isIn),
            lastColumn: days.lastIndexWhere(isIn),
          ),
          width: width,
          top: top,
          step: height + _gap,
          height: height,
          today: today,
          fontSize: height - 3,
          hidesNames: hidesNames,
        );
      case FriendUnderDuties(:final name, :final types, :final sharedOff):
        return [
          ...friendLine(
            context,
            name: name,
            days: days,
            typeOn: (day) => types[day],
            width: width,
            top: top,
            height: height,
            fontSize: height - 2.5,
            opacityOn: _opacityOn,
          ),
          for (final (index, day) in days.indexed)
            if (sharedOff.contains(day))
              Positioned(
                left: index * width + .5,
                width: width - 1,
                top: 0,
                bottom: 0,
                child: Opacity(
                  opacity: isFaded(day) ? .4 : 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: DutyColors.of(context).ok,
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
              ),
        ];
      case NothingUnderDuties() || null:
        return null;
    }
  }

  DateTime _day(int index) => DutyRoster.dayAfter(start, index);

  double _opacityOn(DateTime day) => isFaded(day) ? .4 : 1;

  Iterable<(int, int, DutyType)> _bars() sync* {
    var first = 0;
    while (first < 7) {
      final type = roster.typeOn(_day(first));
      var last = first;
      while (type != null &&
          last < 6 &&
          roster.typeOn(_day(last + 1))?.id == type.id) {
        last++;
      }
      if (type != null) yield (first, last, type);
      first = last + 1;
    }
  }

  Widget _cell(
    BuildContext context,
    DateTime day,
    double dateHeight,
    double barHeight,
  ) {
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
            height: dateHeight,
            constraints: const BoxConstraints(minWidth: 21),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: isToday
                ? BoxDecoration(
                    color: AppColors.main,
                    borderRadius: BorderRadius.circular(dateHeight / 2),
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
