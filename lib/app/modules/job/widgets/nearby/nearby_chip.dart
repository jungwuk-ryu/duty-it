import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_sheet.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Turns nearby postings on, and once on, opens how far they reach.
class NearbyChip extends StatelessWidget {
  const NearbyChip({super.key, required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final on = controller.isNearby;
    final locating = controller.isLocating;
    final radius = controller.nearbyRadiusKm;
    final foreground = on ? AppColors.white : context.colors.text;
    return CategoryTag(
      name: switch ((on, locating)) {
        (false, true) => '위치 찾는 중',
        (true, _) when radius != null => '${radius}km 이내',
        _ => '내 주변',
      },
      isSelected: on,
      leading: locating
          ? SizedBox.square(
              dimension: 13,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: on ? AppColors.white : context.colors.accent,
              ),
            )
          : Icon(on ? Icons.near_me_rounded : Icons.near_me_outlined),
      imageColor: on ? AppColors.white : context.colors.accent,
      backgroundColor: on ? AppColors.main : null,
      textColor: foreground,
      onTap: locating
          ? null
          : on
          ? () => NearbySheet.show(controller)
          : controller.turnOnNearby,
    );
  });
}
