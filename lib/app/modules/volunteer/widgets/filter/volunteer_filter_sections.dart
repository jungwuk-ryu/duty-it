import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/choice_cards.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/region_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Who goes, for programs that not everyone may join.
class VolunteerFilterWhoSection extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterWhoSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final eligibility = controller.draft.eligibility;
    return FilterSection(
      title: '참여 대상',
      note: VolunteerConditionWords.noteOf(eligibility),
      child: AppSegmentedControl<VolunteerEligibility>(
        segments: [
          for (final eligibility in VolunteerEligibility.values)
            AppSegment(value: eligibility, label: eligibility.displayName),
        ],
        selected: eligibility,
        onSelected: (eligibility) {
          HapticFeedback.selectionClick();
          controller.selectEligibility(eligibility);
        },
      ),
    );
  });
}

class VolunteerFilterWhereSection
    extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterWhereSection({super.key});

  @override
  Widget build(BuildContext context) => FilterSection(
    title: '지역',
    child: Obx(
      () => RegionMap(
        picked: controller.draft.regions,
        onChanged: controller.selectRegions,
      ),
    ),
  );
}

/// What one does there, each kind with what it is mostly about.
class VolunteerFilterWhatSection
    extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterWhatSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final draft = controller.draft;
    return FilterSection(
      title: '분야',
      note: '${VolunteerConditionWords.what(draft.categories)} 봉사를 볼게요',
      child: ChoiceCards<VolunteerCategory>(
        choices: [
          for (final category in VolunteerCategory.values)
            Choice(
              value: category,
              title: category.displayName,
              note: VolunteerConditionWords.examplesOf(category),
            ),
        ],
        picked: draft.effectiveCategories,
        onTap: controller.toggleCategory,
      ),
    );
  });
}

/// Whether one goes there.
class VolunteerFilterOnlineSection
    extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterOnlineSection({super.key});

  @override
  Widget build(BuildContext context) => FilterSection(
    title: '활동 방식',
    child: Obx(
      () => AppSegmentedControl<bool?>(
        segments: const [
          AppSegment(value: null, label: '상관없음'),
          AppSegment(value: false, label: '대면'),
          AppSegment(value: true, label: '비대면'),
        ],
        selected: controller.draft.online,
        onSelected: (online) {
          HapticFeedback.selectionClick();
          controller.selectOnline(online);
        },
      ),
    ),
  );
}

/// Whether programs that take applications later are shown.
class VolunteerFilterUpcomingSection
    extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterUpcomingSection({super.key});

  @override
  Widget build(BuildContext context) => FilterSection(
    title: '모집 상태',
    child: Obx(
      () => AppSegmentedControl<bool>(
        segments: const [
          AppSegment(value: true, label: '모집 예정 포함'),
          AppSegment(value: false, label: '모집 중만'),
        ],
        selected: controller.draft.includeUpcoming,
        onSelected: (includesUpcoming) {
          HapticFeedback.selectionClick();
          controller.includeUpcoming = includesUpcoming;
        },
      ),
    ),
  );
}
