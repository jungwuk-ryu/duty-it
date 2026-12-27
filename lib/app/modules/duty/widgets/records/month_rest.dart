import 'dart:async';

import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/records/off_quota_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The days off of the month: which follow each other, and whether there were
/// as many as there should be.
class MonthRest extends StatelessWidget {
  const MonthRest({super.key, required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final roster = store.roster.value;
      final quota = store.monthlyOffDays.value;
      final summary = DutyMonthSummary.of(roster, month, monthlyOffDays: quota);
      return RecordSection(
        title: '쉬는 날',
        aside: [
          '오프 ${summary.offDays}일',
          if (summary.leaveDays > 0) '휴가 ${summary.leaveDays}일',
        ].join(' · '),
        children: [
          if (summary.restRuns.isEmpty)
            const RecordNote('이 달에는 쉬는 날이 없어요', top: 0)
          else ...[
            Wrap(
              spacing: 6,
              runSpacing: 8,
              children: [
                for (final run in summary.restRuns)
                  _RestRun(roster: roster, days: run),
              ],
            ),
            const RecordNote('붙어 있는 만큼 이어서 쉬어요. 밑줄은 토·일·공휴일이에요'),
          ],
          const SizedBox(height: 4),
          ..._facts(roster, summary),
          const SizedBox(height: 14),
          RecordBasis(
            text: '오프 기준은 ${offQuotaWords(quota)}',
            note: '병원마다 달라요',
            action: '바꾸기',
            onTap: () => unawaited(OffQuotaSheet.show(context, month)),
          ),
        ],
      );
    });
  }

  List<Widget> _facts(DutyRoster roster, DutyMonthSummary summary) {
    final quota = summary.offQuota;
    final balance = summary.offBalance;
    final worked = [
      for (final day in summary.holidays)
        if (roster.typeOn(day)?.isShift ?? false) day,
    ];
    final knownHolidays = summary.holidays.where(
      (day) => roster.typeOn(day) != null,
    );
    final longest = summary.longestRest;
    return [
      if (quota != null && balance != null)
        // Half a month is always short of a whole one.
        summary.isComplete
            ? RecordFact(
                tone: balance < 0 ? FactTone.short : FactTone.good,
                label: '받은 오프 ${summary.offDays}일',
                value: balance == 0
                    ? '기준 $quota일과 같아요'
                    : '기준 $quota일보다 ${balance.abs()}일 '
                          '${balance > 0 ? '많아요' : '적어요'}',
              )
            : RecordFact(
                icon: Icons.event_available_outlined,
                label: '지금까지 받은 오프 ${summary.offDays}일',
                value: '기준 $quota일',
              ),
      if (summary.weekends > 0)
        RecordFact(
          icon: Icons.weekend_outlined,
          label: '이틀 다 쉰 주말',
          value: '${summary.weekends}번 중 ${summary.freeWeekends}번',
        ),
      if (summary.holidays.isNotEmpty)
        RecordFact(
          icon: Icons.celebration_outlined,
          label: '공휴일 ${summary.holidays.length}일',
          value: knownHolidays.isEmpty
              ? '아직 비어 있어요'
              : worked.isEmpty
              ? '모두 쉬어요'
              : worked.length < 3
              ? [
                  for (final day in worked)
                    '${KoreanHolidays.nameOf(day)} ${roster.typeOn(day)!.name}',
                ].join(', ')
              : '${worked.length}일 근무',
        ),
      if (longest != null && longest.length > 1)
        RecordFact(
          icon: Icons.bed_outlined,
          label: '가장 길게 쉰 때',
          value: '${DutyWords.dayList(longest)}, ${longest.length}일',
        ),
      RecordFact(
        icon: Icons.bedtime_outlined,
        label: '하루만 쉬고 다시 근무',
        value: summary.singleRests == 0 ? '없음' : '${summary.singleRests}번',
        isLast: true,
      ),
    ];
  }
}

/// Days of rest that follow each other, joined as on the calendar.
class _RestRun extends StatelessWidget {
  const _RestRun({required this.roster, required this.days});

  final DutyRoster roster;
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Semantics(
      label:
          '${DutyWords.span(days.first, days.last)}'
          '${days.length > 1 ? ', ${days.length}일 이어서' : ''}',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final day in days)
              _RestDay(
                day: day,
                tone: roster.typeOn(day)!.kind == DutyKind.leave
                    ? duty.leave
                    : duty.off,
                isFirst: day == days.first,
                isLast: day == days.last,
              ),
          ],
        ),
      ),
    );
  }
}

class _RestDay extends StatelessWidget {
  const _RestDay({
    required this.day,
    required this.tone,
    required this.isFirst,
    required this.isLast,
  });

  final DateTime day;
  final DutyTone tone;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      minWidth: MediaQuery.textScalerOf(context).scale(29),
    ),
    padding: EdgeInsets.fromLTRB(isFirst ? 5 : 0, 5, isLast ? 5 : 0, 5),
    decoration: BoxDecoration(gradient: tone.fill),
    child: Center(
      widthFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: KoreanHolidays.isRedDay(day)
                  ? tone.ink
                  : tone.ink.withValues(alpha: 0),
              width: 1.5,
            ),
          ),
        ),
        child: Text(
          '${day.day}',
          style: TextStyle(
            color: tone.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.25,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ),
  );
}
