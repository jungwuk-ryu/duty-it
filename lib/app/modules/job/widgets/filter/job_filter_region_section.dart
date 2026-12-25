import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_region_map.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class JobFilterRegionSection extends GetView<JobFilterViewController> {
  const JobFilterRegionSection({super.key});

  @override
  Widget build(BuildContext context) => JobFilterSection(
    title: '지역',
    child: Obx(
      () => JobRegionMap(
        picked: controller.filter.workRegions,
        onChanged: controller.selectRegions,
      ),
    ),
  );
}
