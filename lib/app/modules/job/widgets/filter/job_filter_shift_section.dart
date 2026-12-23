import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_subtitle.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_title.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The shifts someone would work. A posting with any other, or one that does
/// not tell its shifts, is left out.
class JobFilterShiftSection extends GetView<JobFilterViewController> {
  const JobFilterShiftSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            SearchFilterSectionTitle('근무 시간'),
            SizedBox(width: 8),
            Flexible(child: SearchFilterSectionSubtitle('고른 근무만 하는 공고를 보여드려요')),
          ],
        ),
        Obx(
          () => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final shift in <ShiftTime?>[null, ...ShiftTime.values])
                IntrinsicWidth(
                  child: CategoryTag(
                    name: shift?.label ?? '전체',
                    isSelected: controller.isShiftSelected(shift),
                    onTap: () => shift == null
                        ? controller.clearSelectedShifts()
                        : controller.toggleShiftSelection(shift),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
