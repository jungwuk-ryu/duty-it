import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/job_filter_counter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The conditions in one sentence, as the list's headline has them, with what
/// was picked in color. Where they leave no postings, it says so and names
/// the condition to take out.
class JobFilterSentence extends GetView<JobFilterViewController> {
  const JobFilterSentence({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final filter = controller.filter;
    final radius = controller.radiusKm;
    final isNearby = controller.isNearby;
    final who = JobConditionWords.who(filter.careerFilters);
    final what = <(String, bool)>[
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
    ];
    final count = controller.count;
    return AnimatedSize(
      duration: DuoMotion.durationOf(context) == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                for (final (words, isPicked) in [
                  (who, filter.careerFilters.isNotEmpty),
                  ('를 위한\n', false),
                  for (final (index, (words, isPicked)) in what.indexed)
                    (index == 0 ? words : ' $words', isPicked),
                ])
                  TextSpan(
                    text: AppUtils.keepWords(words),
                    style: TextStyle(color: isPicked ? colors.accent : null),
                  ),
              ],
            ),
            semanticsLabel: [
              '$who를 위한',
              for (final (words, _) in what) words,
            ].join(' '),
            style: TextStyle(
              color: colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              height: 1.4,
            ),
          ),
          if (count?.postings == 0) _NothingLeft(wayOut: count?.wayOut),
        ],
      ),
    );
  });
}

class _NothingLeft extends GetView<JobFilterViewController> {
  const _NothingLeft({required this.wayOut});

  final ({JobFilterPart part, int postings})? wayOut;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            AppUtils.keepWords('지금은 맞는 공고가 없어요'),
            semanticsLabel: '지금은 맞는 공고가 없어요',
            style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
          ),
        ),
        if (wayOut case (:final part, :final postings))
          TextButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              controller.lift(part);
            },
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 44),
              foregroundColor: colors.accent,
            ),
            child: Text(
              '${switch (part) {
                JobFilterPart.career => '경력',
                JobFilterPart.shifts => '근무',
                JobFilterPart.facilities => '기관',
              }} 조건을 빼면 $postings개',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

/// Shows the list, and says how many postings it will have once that is
/// known.
class JobFilterApplyButton extends GetView<JobFilterViewController> {
  const JobFilterApplyButton({super.key});

  String get _label {
    if (!controller.isAnySet) {
      return controller.opensFromEverything ? '전체 공고 보기' : '공고 보기';
    }
    return switch (controller.count) {
      null || JobFilterCount(postings: 0) => '이 조건으로 보기',
      JobFilterCount(:final postings, isAtLeast: true) => '공고 $postings개 이상 보기',
      JobFilterCount(:final postings) => '공고 $postings개 보기',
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
