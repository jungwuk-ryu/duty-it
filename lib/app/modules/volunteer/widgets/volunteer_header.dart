import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_headline.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_list_controls.dart';
import 'package:duty_it/app/widgets/search_row_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The volunteer list's conditions: the headline that says and changes them,
/// the search and the rest of the filter, and the days someone is free.
class VolunteerHeader extends StatelessWidget {
  const VolunteerHeader({super.key, required this.controller, this.margin = 0});

  final VolunteerFeedController controller;

  /// How far it is from either side, which the days run on through.
  final double margin;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      VolunteerHeadline(controller: controller),
      const SizedBox(height: 14),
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
              // The headline and the days show the others.
              isOn:
                  controller.filter.online != null ||
                  !controller.filter.includeUpcoming,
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
