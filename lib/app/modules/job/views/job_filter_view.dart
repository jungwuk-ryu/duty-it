import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_answer.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_career_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_distance_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_employment_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_facility_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_region_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_shift_section.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// What postings to look for.
class JobFilterView extends GetView<JobFilterViewController> {
  const JobFilterView({super.key});

  @override
  Widget build(BuildContext context) => SentenceFilterPage(
    title: '채용 필터',
    question: '어떤 공고를 찾고 있나요?',
    sections: [
      const JobFilterCareerSection(),
      if (controller.offersShifts) const JobFilterShiftSection(),
      const JobFilterRegionSection(),
      if (controller.offersDistance) const JobFilterDistanceSection(),
      const JobFilterFacilitySection(),
      const JobFilterEmploymentSection(),
    ],
    sentence: const JobFilterSentence(),
    applyButton: const JobFilterApplyButton(),
    resetButton: Obx(
      () => FilterResetButton(
        onReset: controller.isAnySet ? controller.reset : null,
      ),
    ),
  );
}
