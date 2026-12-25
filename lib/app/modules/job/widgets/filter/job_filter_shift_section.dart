import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_section.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The shifts someone would work, all of them until one is left out, as on
/// the list. They look as they do on a posting's roster, only larger.
class JobFilterShiftSection extends GetView<JobFilterViewController> {
  const JobFilterShiftSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    final when = JobConditionWords.when(filter.shifts);
    return JobFilterSection(
      title: '근무',
      note: when == null
          ? '원하지 않는 근무를 누르면 빼고 볼게요'
          : '$when 자리가 있는 공고를 볼게요\n근무 시간을 알 수 없는 공고는 빠져요',
      child: Row(
        spacing: 8,
        children: [
          for (final shift in ShiftTime.values)
            Expanded(
              child: _ShiftCell(
                shift: shift,
                isOn: filter.allowsShift(shift),
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.toggleShift(shift);
                },
              ),
            ),
        ],
      ),
    );
  });
}

class _ShiftCell extends StatelessWidget {
  const _ShiftCell({
    required this.shift,
    required this.isOn,
    required this.onTap,
  });

  final ShiftTime shift;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(14);
    return Semantics(
      label: '${shift.label} 근무 공고',
      toggled: isOn,
      // Without it iOS reads a switch that cannot be used.
      enabled: true,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: DuoMotion.durationOf(context) == Duration.zero
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: isOn
              ? JobRosterCell.fillOf(context, shift)
              : colors.mutedSurface,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            splashFactory: NoSplash.splashFactory,
            highlightColor: colors.text.withValues(alpha: .05),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Column(
                children: [
                  Text(
                    shift.letter,
                    style: TextStyle(
                      color: isOn ? colors.text : colors.disabled,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      shift.label,
                      style: TextStyle(
                        color: isOn ? colors.text : colors.secondaryText,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.2,
                        height: 1.5,
                        decoration: isOn ? null : TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
