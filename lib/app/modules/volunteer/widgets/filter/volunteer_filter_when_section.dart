import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_day_strip.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/joined_cells.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// When someone is free: any of the days of the four weeks ahead, or a day of
/// every week by its name on top, and the parts of the day.
class VolunteerFilterWhenSection
    extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterWhenSection({super.key});

  /// Weeks start on Sunday, as they do on the app's calendar.
  static const _week = [
    Weekday.sunday,
    Weekday.monday,
    Weekday.tuesday,
    Weekday.wednesday,
    Weekday.thursday,
    Weekday.friday,
    Weekday.saturday,
  ];

  static String _hoursOf(VolunteerTimeSlot slot) => switch (slot) {
    VolunteerTimeSlot.morning => '12시 전',
    VolunteerTimeSlot.afternoon => '12~18시',
    VolunteerTimeSlot.evening => '18시부터',
  };

  static String _noteOf(VolunteerFreeTime free) => free.asksAnything
      ? '${VolunteerConditionWords.asked(free)}을 알 수 없는 봉사는 뒤에 모아 보여드려요'
      : '요일을 누르면 매주 그 요일을 골라요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final free = controller.draft.freeTime;
    final today = controller.today;
    final offset = _week.indexOf(Weekday.of(today));
    return FilterSection(
      title: '날짜·시간',
      note: _noteOf(free),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final weekday in _week)
                Expanded(
                  child: _WeekdayName(
                    weekday: weekday,
                    isPicked: free.coversEvery({weekday}, today: today),
                    onTap: () => controller.toggleWeekday(weekday),
                  ),
                ),
            ],
          ),
          JoinedCells<DateTime>(
            cells: [
              for (final (index, day) in VolunteerFreeTime.daysAhead(
                today,
              ).indexed)
                VolunteerDayCell.of(
                  context,
                  day,
                  today: today,
                  column: (index + offset) % _week.length,
                  row: (index + offset) ~/ _week.length,
                ),
            ],
            picked: free.covered(today),
            onTap: controller.toggleDay,
          ),
          const SizedBox(height: 12),
          JoinedCells<VolunteerTimeSlot>(
            cells: [
              for (final slot in VolunteerTimeSlot.values)
                JoinedCell(
                  value: slot,
                  label: slot.displayName,
                  caption: _hoursOf(slot),
                  spoken: '${slot.displayName}, ${_hoursOf(slot)}',
                  column: slot.index,
                ),
            ],
            picked: free.timeSlots,
            onTap: controller.toggleTimeSlot,
          ),
        ],
      ),
    );
  });
}

/// A day of the week above its column, which picks it for every week.
class _WeekdayName extends StatelessWidget {
  const _WeekdayName({
    required this.weekday,
    required this.isPicked,
    required this.onTap,
  });

  final Weekday weekday;
  final bool isPicked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      label: '매주 ${weekday.shortName}요일',
      button: true,
      selected: isPicked,
      excludeSemantics: true,
      onTap: tap,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(10),
        splashFactory: NoSplash.splashFactory,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              padding: const EdgeInsets.symmetric(vertical: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isPicked ? colors.accentSurface : null,
                border: Border.all(
                  color: isPicked ? colors.accent : colors.border,
                ),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                weekday.shortName,
                style: TextStyle(
                  color: isPicked
                      ? colors.accent
                      : switch (weekday) {
                          Weekday.sunday => colors.accent,
                          Weekday.saturday => colors.link,
                          _ => colors.secondaryText,
                        },
                  fontSize: 13,
                  fontWeight: isPicked ? FontWeight.w700 : FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
