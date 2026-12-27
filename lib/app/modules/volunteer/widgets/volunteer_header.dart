import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_list_controls.dart';
import 'package:duty_it/app/widgets/search_row_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The volunteer list's conditions: the search, the way to the filter page,
/// and the days someone is free.
class VolunteerHeader extends StatelessWidget {
  const VolunteerHeader({super.key, required this.controller, this.margin = 0});

  final VolunteerFeedController controller;

  /// How far it is from either side, which the days run on through.
  final double margin;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // As far down as the search of the tab beside it.
      const SizedBox(height: 20),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: HomeSearchBar(
              controller: controller.searchTextEditingController,
              hintText: '기관, 활동 검색',
            ),
          ),
          Obx(
            () => SearchRowButton.filter(
              // The days below show when it is about.
              isOn: controller.filter
                  .copyWith(freeTime: const VolunteerFreeTime())
                  .hasChanges,
              onTap: controller.openFilterPage,
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      VolunteerListControls(controller: controller, margin: margin),
    ],
  );
}
