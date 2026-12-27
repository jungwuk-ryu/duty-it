import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_condition_words.dart';
import 'package:duty_it/app/services/search_filter/event_filter_counter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The conditions in one sentence. Where they leave no events but those that
/// ended, it says so and names the condition to take out.
class EventFilterSentence extends GetView<SearchFilterViewController> {
  const EventFilterSentence({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    final today = controller.today;
    return FilterSentence(
      what: [
        if (EventConditionWords.held(filter.eventPeriod, today: today)
            case final held?)
          (held, true),
        if (filter.withoutClosed)
          ('마감되지 않은', true)
        else if (!filter.showEnded)
          ('종료되지 않은', true),
        if (EventConditionWords.recruiting(
              filter.recruitmentPeriod,
              today: today,
            )
            case final recruiting?)
          (recruiting, true),
        if (filter.host case final host?) ('${host.name} 주최', true),
        if (filter.typeCodes.isNotEmpty)
          (EventConditionWords.what(filter.typeCodes), true)
        // "모든 행사", but "대한간호협회 주최 행사".
        else if (filter.host == null)
          (EventConditionWords.what(const []), false),
        ('행사', false),
      ],
      outcome: _outcome(controller.count),
    );
  });

  Widget? _outcome(EventFilterCount? count) {
    if (count == null || count.current > 0) return null;
    final where = controller.isBookmarks ? '북마크 중에는' : '지금은';
    return FilterLeavesNothing(
      count.ended > 0
          ? '$where 종료된 행사만 ${EventFilterApplyButton.numberOf(count)} 있어요'
          : '$where 맞는 행사가 없어요',
      wayOut: switch (count.wayOut) {
        (:final part, :final count) => (
          label:
              '${switch (part) {
                EventFilterPart.dates => '행사 기간',
                EventFilterPart.types => '카테고리',
                EventFilterPart.recruitment => '모집 기간',
                EventFilterPart.host => '주최',
              }} 조건을 빼면 ${EventFilterApplyButton.numberOf(count)}',
          onTap: () => controller.lift(part),
        ),
        null => null,
      },
    );
  }
}

/// Shows the list, and says how many events that have not ended it will have
/// once that is known.
class EventFilterApplyButton extends GetView<SearchFilterViewController> {
  const EventFilterApplyButton({super.key});

  /// `23개`, `100개 이상`.
  static String numberOf(EventFilterCount count) =>
      '${count.total}개${count.isAtLeast ? ' 이상' : ''}';

  @override
  Widget build(BuildContext context) => Obx(() {
    final count = controller.count;
    final events = controller.isBookmarks ? '북마크한 행사' : '행사';
    final label = switch (count) {
      EventFilterCount(current: > 0) => '$events ${numberOf(count)} 보기',
      _ when !controller.isAnySet => '$events 보기',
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
