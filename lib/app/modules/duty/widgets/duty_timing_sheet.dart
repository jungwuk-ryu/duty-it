import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_rows.dart';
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
  late DutyTiming _timing = switch (_store.timing.value) {
    final timing when timing.knowsCommute => timing,
    final timing => timing.copyWith(commuteMinutes: 40),
  };

  void _save() {
    _store.saveTiming(
      commuteMinutes: _timing.commuteMinutes!,
      prepareMinutes: _timing.prepareMinutes,
      earlyMinutes: _timing.earlyMinutes,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // A day shift as the ward has it, the one worth getting up early for.
    final type = _store.roster.value.types['D']!;
    final shift = type.hasTimes
        ? DutyShift.timed(DateTime.utc(2026), type)
        : null;
    return ConditionSheet(
      title: '출발 시각 맞추기',
      note: '근무마다 출발 · 기상 시각 계산',
      applyLabel: '이대로 쓰기',
      onApply: _save,
      children: [
        DutyTimingRows(
          timing: _timing,
          onChange: (change) => setState(() => _timing = change(_timing)),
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
                '${type.name} 날 ${DutyWords.clockOf(_timing.wakeFor(shift)!)} 기상 · ${DutyWords.clockOf(_timing.leaveFor(shift)!)} 출발',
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
