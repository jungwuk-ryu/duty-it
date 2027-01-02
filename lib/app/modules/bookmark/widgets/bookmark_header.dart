import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/home_tab_button.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_condition_words.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_filter_controls.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:duty_it/app/widgets/filter_line.dart';
import 'package:duty_it/app/widgets/search_row_button.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class BookmarkHeader extends GetView<BookmarkViewController> {
  const BookmarkHeader({super.key});

  SearchFilterService get _eventFilters => Get.find<SearchFilterService>();
  JobFilterService get _jobFilters => Get.find<JobFilterService>();

  /// The order of what is kept, or the way to find more of it.
  Widget _besideTabs() => switch (controller.selectedTab) {
    BookmarkContentTab.event => SortMenu(
      selected: controller.eventSortingType,
      options: EventSortingType.values,
      onSelected: (type) => controller.eventSortingType = type,
    ),
    BookmarkContentTab.job => SortMenu(
      selected: controller.jobSortingType,
      options: JobSortingType.withoutLocation,
      onSelected: (type) => controller.jobSortingType = type,
    ),
    BookmarkContentTab.company => _FindMore(
      label: '병원 찾기',
      onTap: controller.openCompanySearch,
    ),
    BookmarkContentTab.volunteer => _FindMore(
      label: '봉사 찾기',
      onTap: controller.openVolunteerFeed,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Obx(
            () => Row(
              spacing: 8,
              children: [
                Expanded(
                  child: HomeSearchBar(
                    controller: controller.searchTextEditingController,
                    hintText: switch (controller.selectedTab) {
                      BookmarkContentTab.job => '원하는 채용공고를 찾아보세요!',
                      BookmarkContentTab.company => '북마크한 병원을 찾아보세요',
                      BookmarkContentTab.event => '찾으시는 행사가 있나요?',
                      BookmarkContentTab.volunteer => '북마크한 봉사를 찾아보세요',
                    },
                  ),
                ),
                // Companies and volunteer programs have no filters here.
                if (controller.isEventTab || controller.isJobTab)
                  SearchRowButton.filter(
                    isOn: controller.isEventTab
                        ? EventConditionWords.conditions(_eventFilters)
                              .isNotEmpty
                        : JobConditionWords.conditions(_jobFilters.filter)
                              .isNotEmpty,
                    onTap: controller.openCurrentFilterPage,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Obx(() {
            final tabs = Row(
              spacing: 6,
              children: [
                for (final (tab, title) in const [
                  (BookmarkContentTab.event, '행사'),
                  (BookmarkContentTab.volunteer, '봉사'),
                  (BookmarkContentTab.job, '채용'),
                  (BookmarkContentTab.company, '병원'),
                ])
                  Expanded(
                    child: HomeTabButton(
                      isSelected: controller.selectedTab == tab,
                      onTap: () => controller.selectedTab = tab,
                      title: title,
                    ),
                  ),
              ],
            );
            // Large text leaves no room for both on one line.
            if (MediaQuery.textScalerOf(context).scale(14) > 18) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [tabs, _besideTabs()],
              );
            }
            return Row(
              spacing: 4,
              children: [
                Expanded(child: tabs),
                _besideTabs(),
              ],
            );
          }),
          Obx(
            () => switch (controller.selectedTab) {
              BookmarkContentTab.event => const EventFilterLine(),
              BookmarkContentTab.job => FilterLine(
                filters: FilterConditionChips.each(
                  JobConditionWords.conditions(_jobFilters.filter),
                  onChanged: _jobFilters.updateFilter,
                ),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ],
      ),
    );
  }
}

class _FindMore extends StatelessWidget {
  const _FindMore({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    icon: const Icon(Icons.search_rounded, size: 17),
    label: Text('찾기', semanticsLabel: label),
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      foregroundColor: context.colors.icon,
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      shape: const StadiumBorder(),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}
