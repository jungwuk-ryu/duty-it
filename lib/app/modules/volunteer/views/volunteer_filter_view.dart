import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/filter/volunteer_filter_answer.dart';
import 'package:duty_it/app/modules/volunteer/widgets/filter/volunteer_filter_sections.dart';
import 'package:duty_it/app/modules/volunteer/widgets/filter/volunteer_filter_when_section.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// What volunteering to look for.
class VolunteerFilterView extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterView({super.key});

  @override
  Widget build(BuildContext context) => SentenceFilterPage(
    title: '봉사 필터',
    question: '어떤 봉사를 찾고 있나요?',
    sections: const [
      VolunteerFilterWhoSection(),
      VolunteerFilterWhenSection(),
      VolunteerFilterWhereSection(),
      VolunteerFilterWhatSection(),
      VolunteerFilterOnlineSection(),
      VolunteerFilterUpcomingSection(),
    ],
    sentence: const VolunteerFilterSentence(),
    applyButton: const VolunteerFilterApplyButton(),
    resetButton: Obx(
      () => FilterResetButton(
        onReset: controller.draft.hasChanges ? controller.reset : null,
      ),
    ),
  );
}
