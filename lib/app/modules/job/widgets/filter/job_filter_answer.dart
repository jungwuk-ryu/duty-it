import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/job_filter_counter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The conditions in one sentence. Where they leave no postings, it says so
/// and names the condition to take out.
class JobFilterSentence extends GetView<JobFilterViewController> {
  const JobFilterSentence({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    final radius = controller.radiusKm;
    final isNearby = controller.isNearby;
    final count = controller.count;
    return FilterSentence(
      who: (
        JobConditionWords.who(filter.careerFilters),
        filter.careerFilters.isNotEmpty,
      ),
      what: [
        if (JobConditionWords.when(filter.shifts) case final shifts?)
          (shifts, true),
        if (isNearby) (radius == null ? '내 주변' : '내 주변 ${radius}km', true),
        if (!isNearby || filter.workRegions.isNotEmpty)
          (JobConditionWords.where(filter), filter.workRegions.isNotEmpty),
        (
          JobConditionWords.what(filter.facilityTypes),
          filter.facilityTypes.isNotEmpty,
        ),
        if (JobConditionWords.contract(filter.employmentTypes)
            case final contract?)
          (contract, true),
        ('공고', false),
      ],
      outcome: count?.postings != 0
          ? null
          : FilterLeavesNothing(
              '${controller.isBookmarks ? '북마크 중에는' : '지금은'} 맞는 공고가 없어요',
              wayOut: switch (count?.wayOut) {
                (:final part, :final postings) => (
                  label:
                      '${switch (part) {
                        JobFilterPart.career => '경력',
                        JobFilterPart.shifts => '근무',
                        JobFilterPart.facilities => '기관',
                      }} 조건을 빼면 $postings개',
                  onTap: () => controller.lift(part),
                ),
                null => null,
              },
            ),
    );
  });
}

/// Shows the list, and says how many postings it will have once that is
/// known.
class JobFilterApplyButton extends GetView<JobFilterViewController> {
  const JobFilterApplyButton({super.key});

  String get _label {
    final what = controller.isBookmarks ? '북마크한 공고' : '공고';
    if (!controller.isAnySet) {
      return controller.opensFromEverything ? '전체 공고 보기' : '$what 보기';
    }
    return switch (controller.count) {
      null || JobFilterCount(postings: 0) => '이 조건으로 보기',
      JobFilterCount(:final postings, isAtLeast: true) =>
        '$what $postings개 이상 보기',
      JobFilterCount(:final postings) => '$what $postings개 보기',
    };
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final label = _label;
    return Semantics(
      // Said once it is known, not at every step on the way there.
      liveRegion: !(controller.count?.isCounting ?? true),
      child: AppNormalButton(
        text: AppUtils.keepWords(label),
        semanticLabel: label,
        onTap: controller.apply,
      ),
    );
  });
}
