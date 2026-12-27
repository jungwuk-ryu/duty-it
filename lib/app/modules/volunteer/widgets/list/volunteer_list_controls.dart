import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_day_strip.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:duty_it/app/widgets/list_headings.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

/// When someone is free, which is also what the list below is of, what else
/// it is kept to, and the order it is in.
class VolunteerListControls extends StatelessWidget {
  const VolunteerListControls({
    super.key,
    required this.controller,
    this.margin = 0,
  });

  final VolunteerFeedController controller;

  /// How far the days run on past either side.
  final double margin;

  static const _weekend = {Weekday.saturday, Weekday.sunday};

  static String _spokenOf(String when) => '$when에 활동하는 봉사만';

  @override
  Widget build(BuildContext context) => Obx(() {
    final today = controller.today;
    final free = controller.filter.freeTime;
    void change(VolunteerFreeTime next) =>
        controller.applyFilter(controller.filter.copyWith(freeTime: next));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListHeading(
          title: _title(free, today),
          // Its room is kept, so that the days stay under the finger.
          trailing: Visibility(
            visible: free != const VolunteerFreeTime(),
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: _ClearButton(onTap: () => change(const VolunteerFreeTime())),
          ),
        ),
        const SizedBox(height: 2),
        VolunteerDayStrip(
          today: today,
          freeTime: free,
          margin: margin,
          onTap: (day) => change(free.toggling(day, today: today)),
          onDayOver: controller.followCalendar,
        ),
        const SizedBox(height: 6),
        AdaptiveFilterRow(
          children: [
            FilterSwitch(
              label: '주말',
              spoken: _spokenOf('주말'),
              isOn: free.coversEvery(_weekend, today: today),
              onTap: () =>
                  change(free.togglingWeekdays(_weekend, today: today)),
            ),
            for (final slot in VolunteerTimeSlot.values)
              FilterSwitch(
                label: slot.displayName,
                spoken: _spokenOf(slot.displayName),
                isOn: free.timeSlots.contains(slot),
                onTap: () => change(free.togglingTime(slot)),
              ),
            SortMenu(
              selected: controller.sortingType,
              options: VolunteerSortingType.values,
              onSelected: (type) => controller.sortingType = type,
            ),
          ],
        ),
        FilterConditionChips(
          conditions: VolunteerConditionWords.conditions(controller.filter),
          onChanged: controller.applyFilter,
        ),
        LayoutBuilder(
          builder: (context, constraints) => Obx(() {
            final columns = DuoGridGeometry.forWidth(
              context,
              constraints.maxWidth + ListingTile.inset * 2,
            ).columns;
            final notes = _notes(hasGroups: columns == 1);
            if (notes.isEmpty) return const SizedBox.shrink();
            final text = notes.join('. ');
            return Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            );
          }),
        ),
      ],
    );
  });

  String _title(VolunteerFreeTime free, DateTime today) {
    if (controller.searchKeyword case final keyword?) {
      return '‘$keyword’ 검색 결과';
    }
    final when = VolunteerConditionWords.when(free, '활동하는', today: today);
    return when == null ? '언제 시간이 되나요?' : '$when 봉사';
  }

  /// Whose words the lines lead with, once any of them has an intro by AI.
  /// Few postings outside of health care do, and a search shows their titles.
  static String? aiNoteOf(VolunteerFeedController controller) =>
      controller.searchKeyword == null &&
          (controller.pagingState.items?.any(
                (program) => program.value.summary != null,
              ) ??
              false)
      ? '한 줄 소개는 AI가 정리했어요'
      : null;

  /// What to know about the programs below, once there are any. Side by side
  /// they have no group headers, which say the rest.
  List<String> _notes({required bool hasGroups}) {
    final programs = controller.pagingState.items;
    if (programs == null || programs.isEmpty) return const [];
    final free = controller.filter.freeTime;
    final hasSure = programs.any(
      (program) =>
          VolunteerListing.of(program.value).fit(free) == VolunteerFit.yes,
    );
    final asked = VolunteerConditionWords.asked(free);
    return [
      if (hasSure) ?_dayNote(free.days),
      if (!hasGroups) ...[
        if (free.asksAnything)
          hasSure
              ? '$asked을 알 수 없는 봉사는 뒤에 모아 뒀어요'
              : '$asked이 확인된 봉사는 없어요. 신청 전에 확인해 주세요',
        ?aiNoteOf(controller),
      ],
    ];
  }

  /// What a day off can mean, or that several sessions share a card, and that
  /// one day may not be enough.
  static String? _dayNote(Set<DateTime> days) {
    if (days.isEmpty) return null;
    final holidays = days.where(KoreanHolidays.isHoliday).toList();
    return switch (holidays) {
      [] => '회차 날짜와 하루만 참여할 수 있는지는 공고에서 확인해 주세요',
      [final day] =>
        '${day.month}월 ${day.day}일은 공휴일이라 쉬는 곳이 많아요. 신청 전에 확인해 주세요',
      _ => '공휴일에는 쉬는 곳이 많아요. 신청 전에 확인해 주세요',
    };
  }
}

/// Lets go of the days and hours picked.
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    style: TextButton.styleFrom(
      foregroundColor: context.colors.secondaryText,
      minimumSize: const Size(48, 44),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    child: const Text(
      '선택 해제',
      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
    ),
  );
}
