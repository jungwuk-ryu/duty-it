import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How the hospital counts the days off it owes: as many as [monthly], or as
/// many as there are red days in a month.
String offQuotaWords(int? monthly) =>
    monthly == null ? '토·일·공휴일 수만큼' : '한 달에 $monthly일';

/// Asks how many days off the hospital gives. What it changes shows at once.
class OffQuotaSheet extends StatelessWidget {
  const OffQuotaSheet({super.key, required this.month});

  final DateTime month;

  static const _fewest = 6;
  static const _most = 14;

  /// What most months come to.
  static const _usual = 9;

  static Future<void> show(BuildContext context, DateTime month) =>
      ConditionSheet.show(context, (_) => OffQuotaSheet(month: month));

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final roster = store.roster.value;
      final monthly = store.monthlyOffDays.value;
      final summary = DutyMonthSummary.of(
        roster,
        month,
        monthlyOffDays: monthly,
      );
      final year = DutyYearSummary.of(
        roster,
        month.year,
        monthlyOffDays: monthly,
      );
      final quota = summary.offQuota;
      final months = year.complete.length;
      final balance = year.offBalance;
      return ConditionSheet(
        title: '오프 기준',
        note: '병원마다 달라요. 근무표 짜는 분께 들은 대로 골라요',
        children: [
          AppSegmentedControl(
            segments: const [
              AppSegment(value: true, label: '토·일·공휴일 수'),
              AppSegment(value: false, label: '매달 같은 수'),
            ],
            selected: monthly == null,
            onSelected: (byCalendar) =>
                store.saveMonthlyOffDays(byCalendar ? null : _usual),
          ),
          if (monthly != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: StepperRow(
                title: '한 달에 받을 오프',
                note: '달의 길이와 상관없이 같은 수',
                value: monthly,
                words: (days) => '$days일',
                step: 1,
                min: _fewest,
                max: _most,
                onChanged: store.saveMonthlyOffDays,
              ),
            ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: context.colors.mutedSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Semantics(
              liveRegion: true,
              child: RecordHeadline(
                quota == null
                    ? '${month.year}년 공휴일이 아직 정해지지 않았어요'
                    : '${month.month}월 기준 $quota일, 받은 오프 ${summary.offDays}일',
                note: months < 2
                    ? null
                    : '${month.year}년에 채운 $months달은 기준'
                          '${balance == 0
                              ? '만큼 받았어요'
                              : balance > 0
                              ? '보다 $balance일 더 받았어요'
                              : '보다 ${-balance}일 덜 받았어요'}',
              ),
            ),
          ),
          const RecordNote('연차와 다른 휴가는 오프로 세지 않아요. 당일에 쉬라고 한 응급 오프는 오프로 세요'),
        ],
      );
    });
  }
}
