import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_condition_words.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_filter_controls.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/search_row_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The events list's conditions: the search, the way to the filter page, and
/// what the list is kept to.
class HomeHeader extends StatelessWidget {
  final HomeViewController controller;

  const HomeHeader({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 20),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: HomeSearchBar(
              controller: controller.searchTextEditingController,
            ),
          ),
          Obx(
            () => SearchRowButton.filter(
              isOn: EventConditionWords.conditions(
                Get.find<SearchFilterService>(),
              ).isNotEmpty,
              onTap: () => Get.toNamed(Routes.SEARCH_FILTER),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Obx(
        () => EventFilterControls(
          sort: controller.sortingType,
          onSort: (type) => controller.sortingType = type,
        ),
      ),
    ],
  );
}
