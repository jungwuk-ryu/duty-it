import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/widgets/choice_cards.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// What kinds of employers to look at, each with the names people know.
class JobFilterFacilitySection extends GetView<JobFilterViewController> {
  const JobFilterFacilitySection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final picked = controller.filter.facilityTypes;
    return FilterSection(
      title: '기관',
      note: picked.isEmpty
          ? '고르지 않으면 모두 볼게요'
          : '${JobConditionWords.what(picked)} 공고를 볼게요',
      child: ChoiceCards<FacilityType>(
        choices: [
          for (final type in FacilityType.values)
            Choice(
              value: type,
              title: type.displayName,
              note: JobConditionWords.examplesOf(type),
            ),
        ],
        picked: picked,
        onTap: controller.toggleFacilityType,
      ),
    );
  });
}
