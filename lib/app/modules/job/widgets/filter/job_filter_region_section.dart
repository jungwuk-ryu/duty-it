import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/region_map.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class JobFilterRegionSection extends GetView<JobFilterViewController> {
  const JobFilterRegionSection({super.key});

  @override
  Widget build(BuildContext context) => FilterSection(
    title: '지역',
    child: Obx(
      () => RegionMap(
        picked: controller.filter.workRegions,
        onChanged: controller.selectRegions,
      ),
    ),
  );
}
