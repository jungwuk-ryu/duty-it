import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Asks how long the way to work and getting ready take. When to leave and get
/// up follow from it, shown as it is set.
class DutyTimingSheet extends StatefulWidget {
  const DutyTimingSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const DutyTimingSheet());

  @override
  State<DutyTimingSheet> createState() => _DutyTimingSheetState();
}

class _DutyTimingSheetState extends State<DutyTimingSheet> {
  final _store = Get.find<DutyStore>();
  late int _commute = _store.timing.value.commuteMinutes ?? 40;
  late int _prepare = _store.timing.value.prepareMinutes;
  late int _early = _store.timing.value.earlyMinutes;

  static String _length(int? minutes) => DutyWords.length(minutes ?? 0);

  void _save() {
    _store.saveTiming(
      commuteMinutes: _commute,
      prepareMinutes: _prepare,
      earlyMinutes: _early,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final timing = DutyTiming(
      commuteMinutes: _commute,
      prepareMinutes: _prepare,
      earlyMinutes: _early,
    );
    // A day shift as the ward has it, the one worth getting up early for.
    final type = _store.roster.value.types['D']!;
    final day = DateTime.utc(2026);
    final shift = type.hasTimes
        ? DutyShift(
            day: day,
            type: type,
            start: day.add(Duration(minutes: type.startMinute!)),
            end: day.add(Duration(minutes: type.startMinute! + type.length)),
          )
        : null;
    return ConditionSheet(
      title: '출발 시각 맞추기',
      note: '한 번만 정하면 근무마다 출발과 기상 시각을 알려드려요',
      applyLabel: '이대로 쓰기',
      onApply: _save,
      children: [
        StepperRow(
          title: '집에서 병원까지',
          value: _commute,
          words: _length,
          onChanged: (value) => setState(() => _commute = value),
        ),
        StepperRow(
          title: '일어나서 준비',
          note: '씻고 먹고 나서기까지',
          value: _prepare,
          words: _length,
          onChanged: (value) => setState(() => _prepare = value),
        ),
        StepperRow(
          title: '먼저 도착',
          note: '인계 전에 준비하는 시간',
          value: _early,
          words: (minutes) => minutes == 0 ? '없음' : _length(minutes),
          max: 120,
          onChanged: (value) => setState(() => _early = value),
        ),
        if (shift != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: context.colors.mutedSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              AppUtils.keepWords(
                '${type.name} 날에는 '
                '${DutyWords.clockOf(timing.wakeFor(shift)!)}에 일어나 '
                '${DutyWords.clockOf(timing.leaveFor(shift)!)}에 나서요',
              ),
              style: TextStyle(
                color: context.colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
