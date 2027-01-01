import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_rest_check.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Whether the month leaves time to recover, and the duty to watch out for.
class RestGuard extends StatelessWidget {
  const RestGuard({super.key, required this.month, required this.now});

  final DateTime month;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final roster = store.roster.value;
      final summary = DutyMonthSummary.of(roster, month);
      final check = DutyRestCheck.of(roster, month);
      final pressing = check.pressing(now);
      return RecordSection(
        title: '회복 가드',
        aside: '복지부 가이드라인 · 근로기준법',
        children: [
          if (pressing != null)
            _Warning(gap: pressing)
          else
            _AllRested(
              title: summary.isComplete
                  ? '${DateUtils.isSameMonth(month, now) ? '이번 달은' : '${month.month}월은'} 회복 시간이 모두 지켜졌어요'
                  : '넣은 근무까지는 회복 시간이 지켜졌어요',
            ),
          const SizedBox(height: 4),
          ..._facts(roster, summary, check),
        ],
      );
    });
  }

  static String _dates(Iterable<DateTime> days) =>
      days.map(DutyWords.shortDate).join(', ');

  List<Widget> _facts(
    DutyRoster roster,
    DutyMonthSummary summary,
    DutyRestCheck check,
  ) {
    final nights = summary.countOfKind(DutyKind.night);
    final short = check.underElevenHours;
    final long = check.longShifts;
    // A leave for many nights in a month, where the hospital has one.
    final sleepLeave = roster.usable
        .where((type) => type.sleepLeaveNights != null)
        .firstOrNull;
    return [
      if (nights > 0)
        RecordFact(
          tone: summary.longestNightRun <= DutyRestCheck.mostNightsInRow
              ? FactTone.good
              : FactTone.short,
          label: '연속 나이트 최대 ${summary.longestNightRun}일',
          value: summary.longestNightRun <= DutyRestCheck.mostNightsInRow
              ? '기준 ${DutyRestCheck.mostNightsInRow}일 이하'
              : '기준 ${DutyRestCheck.mostNightsInRow}일보다 길어요',
        ),
      if (check.nightRuns > 0)
        RecordFact(
          tone: check.restedNightRuns == check.nightRuns
              ? FactTone.good
              : FactTone.short,
          label: '연속 나이트 뒤 48시간 휴식',
          value: '${check.nightRuns}번 중 ${check.restedNightRuns}번 지킴',
        ),
      RecordFact(
        tone: short.isEmpty ? FactTone.good : FactTone.short,
        label: '11시간 미만 휴식',
        value: short.isEmpty
            ? '없음'
            : '${short.length}번, ${_dates(short.map((gap) => gap.after.day))}',
      ),
      if (long.isNotEmpty)
        RecordFact(
          tone: FactTone.short,
          label: '12시간 넘는 근무',
          value: '${long.length}번, ${_dates(long)}',
        ),
      if (summary.offDays > 0)
        RecordFact(
          icon: Icons.bedtime_outlined,
          label: '오프 ${summary.offDays}일 중 회복일 ${summary.recoveryDays}일',
          value: '온전히 쉬는 날 ${summary.offDays - summary.recoveryDays}일',
          isLast: sleepLeave == null,
        ),
      if (sleepLeave != null)
        RecordFact(
          icon: Icons.hotel_outlined,
          label: '나이트 $nights번',
          value: nights > sleepLeave.sleepLeaveNights!
              ? '${sleepLeave.name} 1일이 생겨요'
              : '${sleepLeave.sleepLeaveNights}번을 넘으면 ${sleepLeave.name} 1일',
          isLast: true,
        ),
    ];
  }
}

/// The rest that is too short, and what is before and after it.
class _Warning extends StatelessWidget {
  const _Warning({required this.gap});

  final RestGap gap;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final day = gap.after.day;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: duty.warnSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Badge(icon: Icons.bolt_rounded, color: duty.warn, ink: duty.warnInk),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppUtils.keepWords(
                    '${DutyWords.dateWithWeekday(day)} ${gap.after.type.name}, '
                    '쉬는 시간이 ${DutyWords.length(gap.rest.inMinutes)}뿐이에요',
                  ),
                  semanticsLabel:
                      '${DutyWords.dateWithWeekday(day)} ${gap.after.type.name}, '
                      '쉬는 시간이 ${DutyWords.length(gap.rest.inMinutes)}뿐이에요',
                  style: TextStyle(
                    color: duty.warnSurfaceInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppUtils.keepWords(
                    '${DutyWords.handover(gap.before, gap.after)} '
                    '${DutyWords.shortfall(gap)}',
                  ),
                  style: TextStyle(
                    color: duty.warnSurfaceInk,
                    fontSize: 13,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => unawaited(DutyDaySheet.show(context, day)),
                  style: TextButton.styleFrom(
                    foregroundColor: duty.warnSurfaceInk,
                    backgroundColor: duty.warnSurfaceInk.withValues(alpha: .1),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      // A button's own style replaces the theme's font.
                      fontFamily: FontFamily.pretendard,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(
                    '자세히',
                    semanticsLabel: '${DutyWords.date(day)} 근무 자세히',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AllRested extends StatelessWidget {
  const _AllRested({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: duty.okSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _Badge(
            icon: Icons.check_rounded,
            color: duty.ok,
            ink: context.colors.canvas,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: RecordHeadline(title, note: '휴식 11시간, 연속 나이트 뒤 48시간 기준이에요'),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.color, required this.ink});

  final IconData icon;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 20, color: ink),
  );
}
