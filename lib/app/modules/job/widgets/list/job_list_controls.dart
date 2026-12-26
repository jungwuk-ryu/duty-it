import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:duty_it/app/widgets/list_headings.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the list below holds, its order, and the shifts it shows: the key to
/// the letters down its side, each of which a tap leaves out.
class JobListControls extends StatelessWidget {
  const JobListControls({super.key, required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    final (title, note) = _titleOf(filter);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListHeading(title: title, note: note),
          const SizedBox(height: 4),
          AdaptiveFilterRow(
            children: [
              for (final shift in ShiftTime.values)
                FilterSwitch(
                  label: shift.label,
                  spoken: '${shift.label} 근무 공고',
                  isOn: filter.allowsShift(shift),
                  leading: JobShiftBox(
                    shift: shift,
                    isFilled: filter.allowsShift(shift),
                    size: 20,
                  ),
                  onTap: () =>
                      controller.applyFilter(filter.togglingShift(shift)),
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
