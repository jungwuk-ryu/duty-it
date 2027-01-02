import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/plans/widgets/add_plan_button.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the chosen day has, by kind, under the month or beside it.
class CalendarAgenda extends StatelessWidget {
  const CalendarAgenda({super.key, required this.controller});

  final CustomCalendarController controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Obx(() {
            final day = controller.selectedDay;
            return Row(
              children: [
                Expanded(child: _SelectedDayTitle(day)),
                if (PlanBook.current != null)
                  AddPlanButton.sign(day: day)
                else
                  const SizedBox(height: 44),
              ],
            );
          }),
        ),
        const SizedBox(height: 4),
        AppAnimatedSize(
          child: Obx(
            () => CalendarDayEntries(
              controller,
              controller.selectedDay,
              onNext: controller.selectDay,
            ),
          ),
        ),
      ],
    ),
  );

  /// What [controller]'s month has on [day], by kind, for wherever a day is
  /// told in full. The colors tell what each asks for, or [byKind] what it is
  /// about, as the marks of the month above do.
  static List<Widget> entrySections(
    CustomCalendarController controller,
    DateTime day, {
    bool byKind = false,
  }) => [
    for (final (index, section) in CalendarAgendaSection.forDay(
      day,
      controller.entriesOn(day),
    ).indexed)
      ..._section(controller, section, first: index == 0, byKind: byKind),
  ];

  static Iterable<Widget> _section(
    CustomCalendarController controller,
    CalendarAgendaSection section, {
    required bool first,
    required bool byKind,
  }) sync* {
    final hue = byKind ? section.entries.first.type.hue : section.tone.hue;
    final expanded = controller.expanded.contains(section.key);
    final limit = expanded ? null : section.limit;
    final shown = limit == null
        ? section.entries
        : section.entries.take(limit).toList();
    if (!first) yield const SizedBox(height: 20);
    yield _SectionHeader(section, hue: hue);
    yield const SizedBox(height: 8);
    for (final entry in shown) {
      yield CalendarEntryCard(
        entry,
        key: ValueKey('${section.key}/${entry.key}'),
        hue: hue,
        kind: section.key == 'ongoing' ? section.label : null,
      );
      yield const SizedBox(height: 8);
    }
    final hidden = section.entries.length - shown.length;
    if (hidden > 0) {
      yield _MoreButton(
        count: hidden,
        onPressed: () => controller.expanded.add(section.key),
      );
    }
  }
}

/// What [controller]'s month has on one day, or why there is nothing to see.
class CalendarDayEntries extends StatelessWidget {
  const CalendarDayEntries(
    this.controller,
    this.day, {
    super.key,
    required this.onNext,
  });

  final CustomCalendarController controller;
  final DateTime day;

  /// Goes to the next day that has something.
  final ValueChanged<DateTime> onNext;

  @override
  Widget build(BuildContext context) => Obx(() {
    if (controller.entriesOn(day).isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: CalendarAgenda.entrySections(controller, day, byKind: true),
      );
    }
    if (controller.isLoading) return const _Loading();
    return _Notice.of(controller) ??
        _FreeDay(next: controller.nextDayWithEntries(day), onNext: onNext);
  });
}

/// Under a month that shows nothing of anybody else's: why that is, and what
/// can be done about it.
class CalendarMonthNotice extends StatelessWidget {
  const CalendarMonthNotice(this.controller, {super.key});

  final CustomCalendarController controller;

  @override
  Widget build(BuildContext context) => AppAnimatedSize(
    child: Obx(() {
      final notice = controller.isLoading ? null : _Notice.of(controller);
      return notice == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: notice,
            );
    }),
  );
}

/// The selected date, with its weekday set back beside it and how far it is
/// from today at the end.
class _SelectedDayTitle extends StatelessWidget {
  const _SelectedDayTitle(this.date);

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final days = date.difference(AppUtils.calendarDay(DateTime.now())).inDays;
    final holiday = KoreanHolidays.nameOf(date);
    final relative = switch (days) {
      0 => '오늘',
      1 => '내일',
      -1 => '어제',
      > 1 => '$days일 후',
      _ => '${-days}일 전',
    };
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${date.month}월 ${date.day}일'),
                TextSpan(
                  text: '  ${AppUtils.weekDay2Text(date.weekday)}요일',
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                  ),
                ),
                if (holiday != null)
                  TextSpan(
                    text: '  $holiday',
                    style: TextStyle(
                      color: DutyColors.of(context).sunday,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
              ],
            ),
            style: TextStyle(
              color: colors.text,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -.4,
              height: 1.40,
            ),
          ),
        ),
        const SizedBox(width: 8),
        DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: days == 0 ? colors.accentSurface : colors.mutedSurface,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: Text(
              relative,
              style: TextStyle(
                color: days == 0 ? colors.accent : colors.secondaryText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.40,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.section, {required this.hue});

  final CalendarAgendaSection section;
  final CalendarHue hue;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final count = section.entries.length;
    return Semantics(
      header: true,
      label: '${section.label} $count개',
      excludeSemantics: true,
      child: Row(
        children: [
          Text(
            section.label,
            style: TextStyle(
              color: hue == CalendarHue.violet
                  ? colors.hueInk(hue)
                  : colors.hueText(hue),
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.40,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: TextStyle(
              color: colors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.40,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colors.secondaryText,
        minimumSize: const Size.fromHeight(40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CalendarEntryCard.radius),
        ),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.40,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('$count개 더 보기'),
          const SizedBox(width: 2),
          const Icon(Icons.expand_more_rounded, size: 18),
        ],
      ),
    );
  }
}

/// A quiet note that the day is free, with the way on to the next day that
/// is not.
class _FreeDay extends StatelessWidget {
  const _FreeDay({required this.next, required this.onNext});

  final DateTime? next;
  final ValueChanged<DateTime> onNext;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final next = this.next;
    return _Panel(
      padding: EdgeInsets.fromLTRB(16, 8, next == null ? 16 : 4, 8),
      // The largest text takes two lines.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.event_available_outlined,
                  size: 20,
                  color: colors.muted,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  '일정 없음',
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.40,
                  ),
                ),
              ),
            ],
          ),
          if (next != null)
            TextButton(
              onPressed: () => onNext(next),
              style: TextButton.styleFrom(
                foregroundColor: colors.secondaryText,
                padding: const EdgeInsets.only(left: 12, right: 6),
                minimumSize: const Size(0, 44),
                textStyle: const TextStyle(
                  fontFamily: FontFamily.pretendard,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.40,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      '다음 일정 ${next.day}일 '
                      '(${AppUtils.weekDay2Text(next.weekday)})',
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A note in place of the day's entries, with the one thing to do about it.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    required this.action,
    required this.onPressed,
    this.message,
  });

  /// Null where the month of [controller] has all there is to have. Read it
  /// where changes are listened to.
  static _Notice? of(CustomCalendarController controller) {
    final calendar = Get.find<CalendarViewController>();
    final data = controller.data.value;
    if (!calendar.layers.any) {
      return _Notice(
        title: '모든 일정 표시 꺼짐',
        action: '모두 보기',
        onPressed: calendar.showAllLayers,
      );
    } else if (data == null) {
      return null;
    } else if (data.failed && controller.entries.every((e) => e.type.isOwn)) {
      return _Notice(
        title: '일정을 불러오지 못했어요',
        message: '연결을 확인하고 다시 시도해 주세요.',
        action: '다시 시도',
        onPressed: controller.retry,
      );
    } else if (calendar.showsBookmarksOnly &&
        data.settled &&
        data.events.isEmpty &&
        (data.jobs ?? const []).isEmpty) {
      return _Notice(
        title: '이번 달 북마크한 일정 없음',
        message: '전체 일정에서 찾아보세요.',
        action: '전체 일정 보기',
        onPressed: calendar.showEverything,
      );
    }
    return null;
  }

  final String title;
  final String? message;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final message = this.message;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.40,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 2),
            Text(
              message,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.40,
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              backgroundColor: colors.accentSurface,
              foregroundColor: colors.accent,
              shape: const StadiumBorder(),
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: const TextStyle(
                fontFamily: FontFamily.pretendard,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.40,
              ),
            ),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}

/// Room held for the day's entries while they load.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '일정을 불러오는 중',
      child: const Column(
        children: [
          _Panel(child: SizedBox(height: 40)),
          SizedBox(height: 8),
          _Panel(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(minHeight: CalendarEntryCard.minHeight),
    padding: padding,
    decoration: BoxDecoration(
      color: CalendarEntryCard.groundOf(context),
      borderRadius: BorderRadius.circular(CalendarEntryCard.radius),
    ),
    child: child,
  );
}
