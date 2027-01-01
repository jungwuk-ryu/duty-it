import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';

/// Something in the phone's calendar, as far as a small week shows it.
class PhoneAppointment {
  const PhoneAppointment({
    required this.title,
    required this.firstDay,
    required this.lastDay,
    required this.color,
    required this.isShownHere,
  });

  final String title;
  final DateTime firstDay;
  final DateTime lastDay;

  /// The color of its calendar.
  final Color color;

  /// Whether that calendar is one of those that show in Duit.
  final bool isShownHere;

  bool isOn(DateTime day) => !day.isBefore(firstDay) && !day.isAfter(lastDay);
}

/// The same week in Duit and in the phone's calendar, and between the two what
/// goes from one to the other. What a choice brings shows at once.
class CalendarLinkStage extends StatelessWidget {
  const CalendarLinkStage({
    super.key,
    required this.week,
    required this.today,
    required this.roster,
    required this.style,
    required this.appointments,
    required this.takesIn,
    required this.onTakeIn,
    required this.putsOut,
    required this.onPutOut,
  });

  /// Its Sunday.
  final DateTime week;
  final DateTime today;
  final DutyRoster roster;
  final DutyEntryStyle style;
  final List<PhoneAppointment> appointments;

  /// Whether the phone's appointments show in Duit.
  final bool takesIn;
  final VoidCallback onTakeIn;

  /// Whether the duties are in the phone's calendar.
  final bool putsOut;
  final VoidCallback onPutOut;

  static const _tile = 30.0;

  @override
  Widget build(BuildContext context) {
    final ways = [
      _Way(
        icon: Icons.arrow_upward_rounded,
        label: '일정 가져오기',
        isOn: takesIn,
        onTap: onTakeIn,
      ),
      _Way(
        icon: Icons.arrow_downward_rounded,
        label: '근무 내보내기',
        isOn: putsOut,
        onTap: onPutOut,
      ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Calendar(
            name: '듀잇',
            spoken: takesIn ? '폰 일정이 함께 보여요' : '폰 일정은 안 보여요',
            week: week,
            today: today,
            least: _tile + 3 + _Chip.height,
            contentOf: (day, turn) => [
              Center(child: DutyTile(roster.typeOn(day), size: _tile)),
              if (takesIn)
                if (_on(day, here: true) case final it?)
                  _Arriving(
                    key: const ValueKey('in'),
                    from: 14,
                    turn: turn,
                    child: _Chip(it.title, color: it.color),
                  ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 14),
            child: stacksForText(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: ways,
                  )
                : Row(
                    spacing: 8,
                    children: [for (final way in ways) Expanded(child: way)],
                  ),
          ),
          _Calendar(
            name: '내 폰 캘린더',
            spoken: putsOut ? '근무가 함께 보여요' : '내 일정만 있어요',
            week: week,
            today: today,
            least: _Chip.height * 3 + 3,
            contentOf: (day, turn) => [
              if (putsOut)
                if (DutyEntry.of(roster, day, style) case final entry?)
                  _Arriving(
                    key: const ValueKey('out'),
                    from: -14,
                    turn: turn,
                    child: _Chip.duty(entry),
                  ),
              if (_on(day) case final it?) _Chip(it.title, color: it.color),
            ],
          ),
        ],
      ),
    );
  }

  /// What a day has room for: the first of what is on it.
  PhoneAppointment? _on(DateTime day, {bool here = false}) => appointments
      .where((it) => it.isOn(day) && (it.isShownHere || !here))
      .firstOrNull;
}

/// Seven days of one of the two, each with what is on it under its date.
class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.name,
    required this.spoken,
    required this.week,
    required this.today,
    required this.least,
    required this.contentOf,
  });

  final String name;
  final String spoken;
  final DateTime week;
  final DateTime today;

  /// Room for the days' content, so that nothing moves as it comes and goes.
  final double least;
  final List<Widget> Function(DateTime day, int turn) contentOf;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      image: true,
      label: '$name, $spoken',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: Text(
              name,
              style: TextStyle(
                color: colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -.2,
                height: 1.4,
              ),
            ),
          ),
          MediaQuery.withNoTextScaling(
            child: Column(
              children: [
                const DutyWeekdays(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: _day(context, DutyRoster.dayAfter(week, i), i),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, DateTime day, int turn) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final isToday = day == today;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 3,
        children: [
          Center(
            child: Container(
              height: 18,
              constraints: const BoxConstraints(minWidth: 22),
              alignment: Alignment.center,
              decoration: isToday
                  ? BoxDecoration(
                      color: AppColors.main,
                      borderRadius: BorderRadius.circular(9),
                    )
                  : null,
              child: Text(
                '${day.day}',
                style: TextStyle(
                  color: isToday
                      ? AppColors.white
                      : day.weekday == DateTime.sunday ||
                            KoreanHolidays.isHoliday(day)
                      ? duty.sunday
                      : day.weekday == DateTime.saturday
                      ? duty.saturday
                      : colors.secondaryText,
                  fontSize: 12,
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.2,
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: least),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 3,
              children: contentOf(day, turn),
            ),
          ),
        ],
      ),
    );
  }
}

/// A line in a day of a calendar app, as those draw them: filled where it
/// lasts all day, with its hour where it begins at one.
class _Chip extends StatelessWidget {
  const _Chip(this.title, {required this.color}) : hour = null, isDuty = false;

  _Chip.duty(DutyEntry entry)
    : title = entry.title,
      color = AppColors.main,
      hour = entry.isAllDay
          ? null
          : entry.start.minute == 0
          ? '${entry.start.hour}시'
          : '${entry.start.hour}:${'${entry.start.minute}'.padLeft(2, '0')}',
      isDuty = true;

  static const height = 17.0;

  final String title;
  final Color color;
  final String? hour;
  final bool isDuty;

  @override
  Widget build(BuildContext context) {
    final isFilled = isDuty && hour == null;
    final style = TextStyle(
      color: isFilled
          ? AppColors.white
          : Color.lerp(color, context.colors.text, .6),
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: -.4,
      height: height / 11,
    );
    Widget line(String text) => Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
      textAlign: isDuty ? TextAlign.center : TextAlign.start,
      style: style,
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isDuty ? 1 : 3),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: isFilled ? color : color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [if (hour case final hour?) line(hour), line(title)],
      ),
    );
  }
}

/// Lets something come over from the other calendar, one day after the other.
class _Arriving extends StatelessWidget {
  const _Arriving({
    super.key,
    required this.from,
    required this.turn,
    required this.child,
  });

  /// How far under its place it sets out, over it where negative.
  final double from;
  final int turn;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = DuoMotion.durationOf(context);
    if (motion == Duration.zero) return child;
    final wait = Duration(milliseconds: 40 * turn);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: wait + motion,
      curve: Interval(
        wait.inMilliseconds / (wait + motion).inMilliseconds,
        1,
        curve: Curves.easeOutCubic,
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, from * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// One of the two ways between the calendars, open or not.
class _Way extends StatelessWidget {
  const _Way({
    required this.icon,
    required this.label,
    required this.isOn,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = isOn ? colors.canvas : colors.text;
    return Semantics(
      container: true,
      toggled: isOn,
      enabled: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: TapScale(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: DuoMotion.durationOf(context),
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isOn ? colors.text : colors.surface,
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: isOn ? colors.text : colors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 5,
              children: [
                Icon(icon, size: 18, color: ink),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.2,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
