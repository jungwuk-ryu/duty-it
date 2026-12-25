import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The volunteer list's search, filter and sorting, pinned above it.
class VolunteerHeader extends StatelessWidget {
  const VolunteerHeader({super.key, required this.controller});

  final VolunteerFeedController controller;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdaptiveSearchHeader(
            search: HomeSearchBar(
              controller: controller.searchTextEditingController,
              hintText: '찾으시는 봉사가 있나요?',
            ),
            filters: Obx(() {
              final filterApplied = controller.hasFilterChanges;
              return AdaptiveFilterRow(
                children: [
                  CategoryTag(
                    name: '전체',
                    isSelected: !filterApplied,
                    onTap: controller.resetFilter,
                  ),
                  const SizedBox(width: 8),
                  CategoryTag(
                    name: '필터',
                    isSelected: filterApplied,
                    imageAsset: Assets.icons.filter.path,
                    imageColor: filterApplied ? AppColors.white : null,
                    backgroundColor: filterApplied ? AppColors.main : null,
                    textColor: filterApplied ? AppColors.white : null,
                    onTap: controller.openFilterPage,
                  ),
                  SortMenu(
                    selected: controller.sortingType,
                    options: VolunteerSortingType.values,
                    onSelected: (type) => controller.sortingType = type,
                  ),
                ],
              );
            }),
          ),
          const VolunteerFilterSummary(),
        ],
      ),
    );
  }
}

/// Keeps the volunteer conditions in force visible and removable one by one.
class VolunteerFilterSummary extends StatelessWidget {
  const VolunteerFilterSummary({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final service = Get.find<VolunteerFilterService>();
    final filter = service.filter;
    final chips = <Widget>[];
    void chip(String label, String removeLabel, VolunteerFilter without) {
      chips.add(
        InputChip(
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          tooltip: label,
          deleteButtonTooltipMessage: removeLabel,
          onDeleted: () => service.updateFilter(without),
        ),
      );
    }

    if (filter.eligibility != VolunteerEligibility.all) {
      chip(
        '${filter.eligibility.displayName} 참여 가능',
        '참여 대상 필터 해제',
        filter.copyWith(eligibility: VolunteerEligibility.all),
      );
    }
    if (filter.categories.isNotEmpty) {
      chip(
        _list([for (final category in filter.categories) category.displayName]),
        '분야 필터 해제',
        filter.copyWith(categories: const {}),
      );
    }
    if (filter.regions.isNotEmpty) {
      chip(
        _list([for (final region in filter.regions) region.displayName]),
        '지역 필터 해제',
        filter.copyWith(regions: const {}),
      );
    }
    if (VolunteerText.days(filter.weekdays) case final days?) {
      chip(days, '요일 필터 해제', filter.copyWith(weekdays: const {}));
    }
    if (filter.timeSlots.isNotEmpty) {
      chip(
        filter.timeSlots.map((slot) => slot.displayName).join('·'),
        '시간대 필터 해제',
        filter.copyWith(timeSlots: const {}),
      );
    }
    if (filter.online case final online?) {
      chip(
        online ? '비대면' : '대면',
        '활동 방식 필터 해제',
        filter.copyWith(online: () => null),
      );
    }
    if (!filter.includeUpcoming) {
      chip('모집 중만', '모집 예정 숨김 해제', filter.copyWith(includeUpcoming: true));
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(spacing: 8, runSpacing: 4, children: chips),
      ),
    );
  });

  // Two names in full; more as the first and how many others.
  static String _list(List<String> names) => names.length <= 2
      ? names.join('·')
      : '${names.first} 외 ${names.length - 1}';
}
