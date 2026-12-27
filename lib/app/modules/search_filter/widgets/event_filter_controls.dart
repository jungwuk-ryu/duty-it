import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_condition_words.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What a list of events is kept to, and its order.
class EventFilterControls extends StatelessWidget {
  const EventFilterControls({
    super.key,
    required this.sort,
    required this.onSort,
  });

  final EventSortingType sort;
  final ValueChanged<EventSortingType> onSort;

  @override
  Widget build(BuildContext context) => Obx(() {
    final service = Get.find<SearchFilterService>();
    final filter = service.filter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveFilterRow(
          children: [
            FilterSwitch(
              label: RecruitmentFilter.withoutClosed.label,
              spoken: '모집이 끝난 행사 제외',
              isOn: filter.withoutClosed,
              onTap: () => service.updateFilter(filter.togglingClosed()),
            ),
            SortMenu(
              selected: sort,
              options: EventSortingType.values,
              onSelected: onSort,
            ),
          ],
        ),
        FilterConditionChips(
          conditions: EventConditionWords.conditions(service),
          onChanged: service.updateFilter,
        ),
      ],
    );
  });
}
