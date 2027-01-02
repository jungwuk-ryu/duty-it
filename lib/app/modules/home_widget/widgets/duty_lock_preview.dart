import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:flutter/material.dart';

/// The top of a locked iPhone with the roster on it: the line over the clock,
/// the next duty and the week, with the person's own duties.
class DutyLockPreview extends StatelessWidget {
  const DutyLockPreview({
    super.key,
    required this.roster,
    this.timing = const DutyTiming(),
    this.now,
  }) : _half = null;

  /// Only what goes in one place under the clock: the next duty, or the week.
  const DutyLockPreview.half({
    super.key,
    required this.roster,
    this.timing = const DutyTiming(),
    this.now,
    required bool isWeek,
  }) : _half = isWeek;

  static const halfSize = Size(137, 58);

  /// Whether the half is the week. Null for all of it.
  final bool? _half;

  final DutyRoster roster;
  final DutyTiming timing;

  /// Now by Korea's wall clock.
  final DateTime? now;

  static TextStyle _style(double size, FontWeight weight, {double alpha = 1}) =>
      TextStyle(
        color: AppColors.white.withValues(alpha: alpha),
        fontSize: size,
        fontWeight: weight,
        letterSpacing: -.3,
        height: 1.3,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  @override
  Widget build(BuildContext context) {
    final now = this.now ?? DateTime.now().toUtc().seoulWallTime;
    final shown = WidgetDuty.forHomeScreen(roster);
    final card = WidgetDuty.cardAt(now, shown, timing: timing);
    final lock = card.lock;
    final left = lock?.counts ?? false
        ? ' ${[for (final (count, unit) in DutyWords.countdown(card.to!.difference(now).inMinutes)) '$count$unit'].join(' ')}'
        : '';
    final today = AppUtils.calendarDay(now);
    final next = _next(
      lock?.title ?? card.title,
      '${lock?.text ?? card.detail}$left',
      lock?.note,
      shown.shiftAt(now),
      now,
    );
    final week = _week(shown, today);
    if (_half case final isWeek?) {
      return MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(size: halfSize, child: isWeek ? week : next),
      );
    }
    return HomeWidgetSurface(
      width: 320,
      height: null,
      label: '잠금 화면 미리보기',
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      background: const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF232B52), Color(0xFF4A3F78)],
            ),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${now.day}일 (${AppUtils.weekDay2Text(now.weekday)})  '
              '${lock?.line ?? card.title}$left',
              style: _style(15, FontWeight.w600),
            ),
          ),
          Text(
            '${now.hour}:${now.minute.toString().padLeft(2, '0')}',
            textAlign: TextAlign.center,
            style: _style(64, FontWeight.w600).copyWith(height: 1.12),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 58,
            child: Row(
              children: [
                Expanded(child: next),
                const SizedBox(width: 14),
                Expanded(child: week),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _fitted(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(text, style: style),
  );

  static Widget _next(
    String title,
    String text,
    String? note,
    DutyShift? shift,
    DateTime now,
  ) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _fitted(title, _style(15, FontWeight.w700)),
      _fitted(text, _style(13, FontWeight.w600)),
      if (shift != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: LinearProgressIndicator(
            value:
                now.difference(shift.start).inMinutes /
                shift.end.difference(shift.start).inMinutes,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            color: AppColors.white,
            backgroundColor: AppColors.white.withValues(alpha: .3),
          ),
        )
      else if (note != null)
        _fitted(note, _style(11, FontWeight.w500, alpha: .8)),
    ],
  );

  static Widget _week(DutyRoster roster, DateTime today) => Row(
    children: [
      for (var ahead = 0; ahead < 7; ahead++)
        Expanded(
          child: _day(roster, DutyRoster.dayAfter(today, ahead), ahead == 0),
        ),
    ],
  );

  static Widget _day(DutyRoster roster, DateTime day, bool isToday) {
    final type = roster.typeOn(day);
    final isNight = type?.kind == DutyKind.night;
    final isOff = roster.isOff(day);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          AppUtils.weekDay2Text(day.weekday),
          style:
              _style(
                10.5,
                isToday ? FontWeight.w800 : FontWeight.w600,
                alpha: isToday ? 1 : .8,
              ).copyWith(
                decoration: isToday ? TextDecoration.underline : null,
                decorationColor: AppColors.white,
              ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 18,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 1),
          alignment: Alignment.center,
          decoration: type == null
              ? null
              : BoxDecoration(
                  color: isOff || isNight
                      ? (isNight ? AppColors.white : null)
                      : AppColors.white.withValues(alpha: .25),
                  // The day a night is slept away on is half a day off.
                  gradient: isOff && roster.isRecovery(day)
                      ? LinearGradient(
                          colors: [
                            for (final alpha in [.36, .36, .0, .0])
                              AppColors.white.withValues(alpha: alpha),
                          ],
                          stops: const [0, .5, .5, 1],
                        )
                      : null,
                  border: isOff
                      ? Border.all(color: AppColors.white.withValues(alpha: .6))
                      : null,
                  borderRadius: BorderRadius.circular(6),
                ),
          child: type == null
              ? Text('·', style: _style(13, FontWeight.w800))
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: DutyLetterText(
                    type,
                    size: 13,
                    color: isNight ? AppColors.black : AppColors.white,
                  ),
                ),
        ),
      ],
    );
  }
}
