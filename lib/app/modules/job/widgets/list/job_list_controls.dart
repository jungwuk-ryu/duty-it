import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What the list below holds, its order, and the shifts it shows: the key to
/// the letters down its side, each of which a tap leaves out.
class JobListControls extends StatelessWidget {
  const JobListControls({super.key, required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final filter = controller.filter;
    final (title, note) = _titleOf(filter);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              AppUtils.keepWords(title),
              semanticsLabel: title,
              style: TextStyle(
                color: colors.text,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -.4,
                height: 1.4,
              ),
            ),
          ),
          if (note != null)
            Text(
              AppUtils.keepWords(note),
              semanticsLabel: note,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            ),
          const SizedBox(height: 4),
          AdaptiveFilterRow(
            children: [
              for (final shift in ShiftTime.values)
                _ShiftSwitch(
                  shift: shift,
                  isOn: filter.allowsShift(shift),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    controller.applyFilter(filter.togglingShift(shift));
                  },
                ),
              SortMenu(
                selected: controller.sortingType,
                // A list a widget opened has no place to measure from.
                options: controller.openedConditions == null
                    ? JobSortingType.values
                    : JobSortingType.withoutLocation,
                onSelected: (type) => controller.sortingType = type,
              ),
            ],
          ),
        ],
      ),
    );
  });

  (String title, String? note) _titleOf(JobFilter filter) {
    if (controller.searchQuery.value case final query when query.isNotEmpty) {
      return ('‘$query’ 검색 결과', null);
    }
    if (controller.showsNearby) return ('가까운 공고', null);
    final careers = filter.careerFilters;
    if (careers.isEmpty) {
      return (controller.hasFilterChanges ? '조건에 맞는 공고' : '전체 공고', null);
    }
    if (careers.every((career) => career.isExperienced)) {
      return ('경력을 찾는 공고', null);
    }
    if (careers.any((career) => career.isExperienced)) {
      return ('조건에 맞는 공고', null);
    }
    // Some of them do not say, or say it in two ways.
    return (
      '경력 필수를 뺀 공고',
      careers.contains(JobCareerFilter.graduate)
          ? '대부분 간호사 면허가 나온 뒤에 지원할 수 있어요'
          : null,
    );
  }
}

class _ShiftSwitch extends StatelessWidget {
  const _ShiftSwitch({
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
    return Semantics(
      label: '${shift.label} 근무 공고',
      toggled: isOn,
      // Without it iOS reads a switch that cannot be used.
      enabled: true,
      onTap: onTap,
      excludeSemantics: true,
      child: CategoryTag(
        compact: true,
        name: shift.label,
        isSelected: isOn,
        leading: JobShiftBox(shift: shift, isFilled: isOn, size: 20),
        textColor: isOn ? colors.text : colors.muted,
        backgroundColor: isOn ? colors.mutedSurface : colors.canvas,
        borderColor: isOn ? colors.mutedSurface : colors.border,
        onTap: onTap,
      ),
    );
  }
}
