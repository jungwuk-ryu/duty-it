import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_counter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The conditions in one sentence. Where they leave no programs, or none that
/// are sure to fit, it says so.
class VolunteerFilterSentence extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterSentence({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final draft = controller.draft;
    final what = (
      VolunteerConditionWords.what(draft.categories),
      draft.categories.isNotEmpty,
    );
    final how = switch (draft.online) {
      final isOnline? => (isOnline ? '비대면' : '대면', true),
      null => null,
    };
    return FilterSentence(
      who: (
        VolunteerConditionWords.who(draft.eligibility),
        draft.eligibility != VolunteerEligibility.all,
      ),
      forWhom: VolunteerConditionWords.forWhom(draft.eligibility),
      what: [
        if (VolunteerConditionWords.when(
              draft.freeTime,
              '하는',
              today: controller.today,
            )
            case final time?)
          (time, true),
        if (!draft.includeUpcoming) ('모집 중인', true),
        (VolunteerConditionWords.where(draft), draft.regions.isNotEmpty),
        // "모든 비대면 봉사", but "비대면 간호 봉사".
        if (VolunteerConditionWords.saysWhich(draft.categories)) ...[
          what,
          ?how,
        ] else ...[
          ?how,
          what,
        ],
        ('봉사', false),
      ],
      outcome: _outcome(controller.count),
    );
  });

  Widget? _outcome(VolunteerFilterCount? count) {
    if (count == null || count.certain > 0) return null;
    if (count.unsure > 0) {
      return FilterLeavesNothing(
        '시간이 맞는지 확인이 필요한 봉사만 ${VolunteerFilterApplyButton.numberOf(count)} 있어요',
      );
    }
    return FilterLeavesNothing(
      '지금은 맞는 봉사가 없어요',
      wayOut: switch (count.wayOut) {
        (:final part, :final count) => (
          label:
              '${switch (part) {
                VolunteerFilterPart.freeTime => '날짜·시간',
                VolunteerFilterPart.regions => '지역',
                VolunteerFilterPart.categories => '분야',
                VolunteerFilterPart.online => '활동 방식',
                VolunteerFilterPart.eligibility => '참여 대상',
              }} 조건을 빼면 ${VolunteerFilterApplyButton.numberOf(count)}',
          onTap: () => controller.lift(part),
        ),
        null => null,
      },
    );
  }
}

/// Shows the list, and says how many programs it will have once that is
/// known.
class VolunteerFilterApplyButton
    extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterApplyButton({super.key});

  /// `23개`, `50개 이상`.
  static String numberOf(VolunteerFilterCount count) =>
      '${count.total}개${count.isAtLeast ? ' 이상' : ''}';

  @override
  Widget build(BuildContext context) => Obx(() {
    final count = controller.count;
    final label = switch (count) {
      VolunteerFilterCount(certain: > 0) => '봉사 ${numberOf(count)} 보기',
      _ when !controller.draft.hasChanges => '봉사 보기',
      _ => '이 조건으로 보기',
    };
    return Semantics(
      // Said once it is known.
      liveRegion: count != null,
      child: AppNormalButton(
        text: AppUtils.keepWords(label),
        semanticLabel: label,
        onTap: controller.apply,
      ),
    );
  });
}
