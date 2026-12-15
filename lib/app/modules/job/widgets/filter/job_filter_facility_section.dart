import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_subtitle.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_title.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class JobFilterFacilitySection extends GetView<JobFilterViewController> {
  const JobFilterFacilitySection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SearchFilterSectionTitle('기관 유형'),
            SizedBox(width: 8),
            SearchFilterSectionSubtitle('중복 선택 가능'),
          ],
        ),
        Obx(
          () => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              IntrinsicWidth(
                child: CategoryTag(
                  name: '전체',
                  isSelected: controller.isFacilityTypeSelected(null),
                  onTap: controller.clearSelectedFacilityTypes,
                ),
              ),
              ...controller.facilityTypes.map(
                (type) => IntrinsicWidth(
                  child: CategoryTag(
                    name: type.displayName,
                    isSelected: controller.isFacilityTypeSelected(type),
                    onTap: () => controller.toggleFacilityTypeSelection(type),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
