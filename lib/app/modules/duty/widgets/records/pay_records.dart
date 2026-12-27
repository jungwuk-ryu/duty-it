import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_pay.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/records/wage_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Hours, extra pay and leave of the months it is given. The money stays
/// covered until it is tapped, and is not there at all before the person says
/// what they earn.
class PayRecords extends StatelessWidget {
  const PayRecords._({
    required this.roster,
    required this.months,
    required this.today,
    required this.isYear,
  });

  PayRecords.month({
    required DutyRoster roster,
    required DutyMonthSummary month,
    required DateTime today,
  }) : this._(roster: roster, months: [month], today: today, isYear: false);

  const PayRecords.year({
    required DutyRoster roster,
    required List<DutyMonthSummary> months,
    required DateTime today,
  }) : this._(roster: roster, months: months, today: today, isYear: true);

  final DutyRoster roster;
  final List<DutyMonthSummary> months;
  final DateTime today;
  final bool isYear;

  int _sum(int Function(DutyMonthSummary month) value) =>
      months.fold(0, (sum, month) => sum + value(month));

  static String _hours(int minutes) => minutes >= 1000 * 60
      ? '${DutyWords.grouped((minutes / 60).round())}시간'
      : DutyWords.length(minutes);

  /// Overtime as far as it is written down; nobody has to.
  String get _overtime {
    final minutes = _sum((month) => month.overtimeMinutes);
    if (minutes > 0) return '초과 ${_hours(minutes)}';
    final written = months.any(
      (month) =>
          DutyRoster.daysOf(month.month)
              .any((day) => roster.dayOf(day).overtimeMinutes != null),
    );
    return written ? '초과 없음' : '초과 기록 없음';
  }

  RecordFigure _leave() {
    final own = _sum((month) => month.leaveQuarters);
    if (isYear) {
      return RecordFigure(
        value: DutyWords.quarters(own),
        label: '쓴 연차',
        note: '${months.length}달 합계',
      );
    }
    final year = months.single.month.year;
    var all = 0;
    for (var month = 1; month <= 12; month++) {
      all += DutyMonthSummary.of(
        roster,
        DateTime.utc(year, month),
      ).leaveQuarters;
    }
    return RecordFigure(
      value: DutyWords.quarters(own),
      label: '쓴 연차',
      note:
          '${year == today.year ? '올해' : '$year년'} '
          '${DutyWords.quarters(all)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    final space = Get.find<DutySpaceController>();
    return Obx(() {
      final wage = store.wage.value;
      final pays = [
        for (final month in months)
          DutyExtraPay.of(roster, month.month, wage: wage),
      ];
      int minutes(int Function(DutyExtraPay pay) value) =>
          pays.fold(0, (sum, pay) => sum + value(pay));
      final hasWage = wage.perHour != null;
      final shown = hasWage && space.showsPay.value;
      final won = pays.fold(0, (sum, pay) => sum + (pay.extraWon(wage) ?? 0));
      final isAhead = !isYear && months.single.month.isAfter(today);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RecordFigures([
            RecordFigure(
              value: _hours(_sum((month) => month.workMinutes)),
              label: isAhead ? '근무 예정' : '근무 시간',
              note: isAhead ? '초과는 기록 전' : _overtime,
            ),
            if (hasWage)
              RecordFigure(
                value: shown ? DutyWords.aboutWon(won) : '••••',
                label: '야간·휴일 가산',
                note: shown ? '예상 금액' : '눌러서 보기',
                icon: shown
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                spoken: shown
                    ? '야간·휴일 가산 예상 금액 ${DutyWords.aboutWon(won)}, 눌러서 가리기'
                    : '야간·휴일 가산 예상 금액, 눌러서 보기',
                onTap: () => space.showsPay.toggle(),
              )
            else
              RecordFigure(
                value: _hours(
                  minutes((pay) => pay.nightMinutes + pay.standbyNightMinutes),
                ),
                label: '야간 시간',
                note:
                    '휴일 ${_hours(minutes((pay) => pay.holidayMinutes + pay.standbyHolidayMinutes))}',
              ),
            _leave(),
          ]),
          if (shown && !isYear)
            _PayLines(pay: pays.single, wage: wage)
          else if (shown)
            const RecordNote('연장 근무를 뺀 예상 금액이에요. 달마다 자세히 볼 수 있어요'),
          const RecordDivider(),
          RecordBasis(
            text: !hasWage
                ? '통상시급을 넣으면 수당을 계산해요'
                : shown
                ? '통상시급 ${DutyWords.grouped(wage.perHour!)}원'
                : '수당은 통상시급으로 계산해요',
            note: !hasWage
                ? '이 기기에만 저장돼요'
                : !shown
                ? '금액을 보면 기준도 보여요'
                : wage.hourlyWon != null
                ? '직접 넣은 시급'
                : '월 ${DutyWords.grouped(wage.monthlyWon!)}원 ÷ '
                      '${DutyWage.monthlyHours}시간',
            action: hasWage ? '급여 기준' : '시급 넣기',
            onTap: () => unawaited(WageSheet.show(context, months.last.month)),
          ),
        ],
      );
    });
  }
}

/// Where the amount comes from, to hold against the payslip.
class _PayLines extends StatelessWidget {
  const _PayLines({required this.pay, required this.wage});

  final DutyExtraPay pay;
  final DutyWage wage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = pay.lines(wage);
    final overtime = pay.overtimeWon(wage) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        for (final line in lines)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(
                    line.label,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  Text(
                    '${DutyWords.grouped(line.won)}원',
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (lines.isEmpty) const RecordNote('이 달에는 야간과 휴일 근무가 없어요', top: 0),
        if (overtime > 0)
          RecordNote(
            '기록한 초과 근무 ${DutyWords.length(pay.overtimeMinutes)}이 인정되면 '
            '${DutyWords.grouped(overtime)}원이 더해져요',
            top: 6,
          ),
      ],
    );
  }
}
