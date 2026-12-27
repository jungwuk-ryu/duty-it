import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/filter/event_filter_answer.dart';
import 'package:duty_it/app/modules/search_filter/widgets/filter/event_filter_sections.dart';
import 'package:duty_it/app/modules/search_filter/widgets/filter/event_filter_when_section.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// What events to look for.
class SearchFilterView extends GetView<SearchFilterViewController> {
  const SearchFilterView({super.key});

  @override
  Widget build(BuildContext context) => SentenceFilterPage(
    title: '행사 필터',
    question: '어떤 행사를 찾고 있나요?',
    sections: const [
      EventFilterWhenSection(),
      EventFilterWhatSection(),
      EventFilterRecruitmentSection(),
      EventFilterHostSection(),
      EventFilterEndedSection(),
    ],
    sentence: const EventFilterSentence(),
    applyButton: const EventFilterApplyButton(),
    resetButton: Obx(
      () => FilterResetButton(
        onReset: controller.canReset ? controller.reset : null,
      ),
    ),
  );
}
