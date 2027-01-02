import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:duty_it/app/widgets/filter_line.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/material.dart';

/// The shifts a list of jobs shows, which are the key to the letters down its
/// side and which a tap leaves out, its order, and its other conditions.
class JobFilterControls extends StatelessWidget {
  const JobFilterControls({
    super.key,
    required this.filter,
    required this.onChanged,
    required this.conditions,
    required this.sort,
    required this.sorts,
    required this.onSort,
    this.offersShifts = true,
  });

  final JobFilter filter;
  final ValueChanged<JobFilter> onChanged;

  /// Those that show nowhere else.
  final List<FilterCondition<JobFilter>> conditions;
  final JobSortingType sort;
  final List<JobSortingType> sorts;
  final ValueChanged<JobSortingType> onSort;

  /// Whether the shifts can be left out here.
  final bool offersShifts;

  @override
  Widget build(BuildContext context) {
    final menu = SortMenu(selected: sort, options: sorts, onSelected: onSort);
    if (!offersShifts) {
      return FilterLine(
        filters: FilterConditionChips.each(conditions, onChanged: onChanged),
        sort: menu,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                onTap: () => onChanged(filter.togglingShift(shift)),
              ),
            menu,
          ],
        ),
        FilterConditionChips(conditions: conditions, onChanged: onChanged),
      ],
    );
  }
}
