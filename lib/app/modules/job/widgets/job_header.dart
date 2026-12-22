import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_chip.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class JobHeader extends StatelessWidget {
  final JobViewController controller;

  const JobHeader({super.key, required this.controller});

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
              hintText: '원하는 채용공고를 찾아보세요!',
            ),
            filters: Obx(() {
              if (controller.openedConditions case final opened?) {
                return _OpenedConditions(
                  conditions: opened,
                  onOwnFilter: controller.returnToOwnFilter,
                  onEdit: controller.openJobFilterPage,
                  // A widget's list has no place to measure from.
                  sortMenu: SortMenu(
                    selected: controller.sortingType,
                    options: JobSortingType.withoutLocation,
                    onSelected: (type) => controller.sortingType = type,
                  ),
                );
              }
              final sortMenu = SortMenu(
                selected: controller.sortingType,
                options: JobSortingType.values,
                onSelected: (type) => controller.sortingType = type,
              );
              final filterService = Get.find<JobFilterService>();
              final filterApplied = filterService.hasFilterChanges();

              return AdaptiveFilterRow(
                children: [
                  CategoryTag(
                    name: '전체',
                    isSelected: !filterApplied && !controller.isNearby,
                    onTap: controller.showEverything,
                  ),
                  const SizedBox(width: 8),
                  CategoryTag(
                    name: '필터',
                    isSelected: filterApplied,
                    imageAsset: Assets.icons.filter.path,
                    imageColor: filterApplied ? AppColors.white : null,
                    backgroundColor: filterApplied ? AppColors.main : null,
                    textColor: filterApplied ? AppColors.white : null,
                    onTap: controller.openJobFilterPage,
                  ),
                  const SizedBox(width: 8),
                  NearbyChip(controller: controller),
                  sortMenu,
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// The conditions a home-screen widget opened the list with, beside the way
/// back to the person's own filter.
class _OpenedConditions extends StatelessWidget {
  const _OpenedConditions({
    required this.conditions,
    required this.onOwnFilter,
    required this.onEdit,
    required this.sortMenu,
  });

  final JobListConditions conditions;
  final VoidCallback onOwnFilter;
  final VoidCallback onEdit;
  final Widget sortMenu;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              CategoryTag(name: '내 필터', isSelected: false, onTap: onOwnFilter),
              const SizedBox(width: 8),
              CategoryTag(
                name: WidgetText.conditions(
                  conditions.filter.workRegions,
                  conditions.filter.facilityTypes,
                ),
                isSelected: true,
                imageAsset: Assets.icons.filter.path,
                imageColor: AppColors.white,
                backgroundColor: AppColors.main,
                textColor: AppColors.white,
                onTap: onEdit,
              ),
            ],
          ),
        ),
      ),
      sortMenu,
    ],
  );
}
