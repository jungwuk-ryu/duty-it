import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/calendar/widgets/deadline_section.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_section.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/diary/widgets/practice_diary.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_section.dart';
import 'package:duty_it/app/modules/plans/widgets/add_plan_button.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The selected day's entries by kind, on a raised sheet under the month on
/// phones and on a card beside it on wide windows.
class CalendarAgenda extends StatelessWidget {
  const CalendarAgenda({
    super.key,
    required this.controller,
    this.scrollController,
    this.showHandle = true,
    this.bottomInset = 0,
  });

  static const _radius = 24.0;
  static const _padding = 20.0;

  final CustomCalendarController controller;
  final ScrollController? scrollController;
  final bool showHandle;

  /// How far the sheet runs on behind the floating tab bar, which its list
  /// leaves clear at the end.
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = showHandle
        ? const BorderRadius.vertical(top: Radius.circular(_radius))
        : BorderRadius.circular(_radius);
    final canAdd = PlanBook.current != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x47000000) : const Color(0x141F2937),
            blurRadius: 24,
            // A sheet rises from the foot of the page; a card sits on it.
            offset: Offset(0, showHandle ? -4 : 8),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.border.withValues(alpha: .8)),
          borderRadius: radius,
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomScrollView(
          controller: scrollController,
          // The sheet itself gives under the finger; a list that bounced as
          // well could be left pulled down when the sheet settles.
          physics: const ClampingScrollPhysics(),
          slivers: [
            PinnedHeaderSliver(
              child: ColoredBox(
                color: colors.surface,
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showHandle)
                          const AppBottomSheetHandle(
                            topPadding: 10,
                            bottomPadding: 10,
                          )
                        else
                          const SizedBox(height: _padding),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            _padding,
                            0,
                            canAdd ? 48 : _padding,
                            12,
                          ),
                          child: Obx(
                            () => _SelectedDayTitle(controller.selectedDay),
                          ),
                        ),
                      ],
                    ),
                    if (canAdd)
                      // Beside the title, and high enough for a finger.
                      Positioned(
                        top: showHandle ? 16 : _padding - 8,
                        right: 4,
                        bottom: 4,
                        child: Center(
                          child: Obx(
                            () =>
                                AddPlanButton.sign(day: controller.selectedDay),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: _padding),
              sliver: Obx(() => _body()),
            ),
            if (DecorController.current != null)
              SliverPadding(
                // The cards bring the rest of the padding along.
                padding: const EdgeInsets.symmetric(horizontal: _padding - 16),
                sliver: SliverToBoxAdapter(
                  child: DDayCard(
                    month: controller.calendarMonth,
                    onDay: controller.selectDay,
                  ),
                ),
              ),
            const SliverToBoxAdapter(
              child: DeadlineSection(
                margin: EdgeInsets.fromLTRB(_padding, 20, _padding, 0),
              ),
            ),
            const SliverToBoxAdapter(
              child: CandidacySection(
                margin: EdgeInsets.fromLTRB(_padding, 20, _padding, 0),
              ),
            ),
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: _padding - 16),
              sliver: SliverToBoxAdapter(child: WaitingSection()),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: _padding - 16),
              sliver: SliverToBoxAdapter(
                child: PracticeDiary(day: () => controller.selectedDay),
              ),
            ),
            SliverPadding(padding: EdgeInsets.only(top: 24 + bottomInset)),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final calendar = Get.find<CalendarViewController>();
    final day = controller.selectedDay;
    final entries = controller.entriesOn(day);
    if (entries.isNotEmpty) {
      return SliverList.list(children: entrySections(controller, day));
    }
    final data = controller.data.value;
    final Widget child;
    if (data == null || controller.isLoading) {
      child = const _Loading();
    } else if (!calendar.layers.any) {
      child = _Notice(
        title: '표시할 일정을 모두 껐어요',
        action: '모두 보기',
        onPressed: calendar.showAllLayers,
      );
    } else if (data.failed && controller.entries.every((e) => e.type.isOwn)) {
      child = _Notice(
        title: '일정을 불러오지 못했어요',
        message: '연결을 확인하고 다시 시도해 주세요.',
        action: '다시 시도',
        onPressed: controller.retry,
      );
    } else if (calendar.showsBookmarksOnly &&
        data.settled &&
        data.events.isEmpty &&
        (data.jobs ?? const []).isEmpty) {
      child = _Notice(
        title: '이번 달 북마크한 일정이 없어요',
        message: '전체 일정에서 관심 있는 행사와 공고를 찾아보세요.',
        action: '전체 일정 보기',
        onPressed: calendar.showEverything,
      );
    } else {
      child = _FreeDay(
        next: controller.nextDayWithEntries(day),
        onNext: controller.selectDay,
      );
    }
    return SliverToBoxAdapter(child: child);
  }

  /// What [controller]'s month has on [day], by kind, for wherever a day is
  /// told in full.
  static List<Widget> entrySections(
    CustomCalendarController controller,
    DateTime day,
  ) => [
    for (final (index, section) in CalendarAgendaSection.forDay(
      day,
      controller.entriesOn(day),
    ).indexed)
      ..._section(controller, section, first: index == 0),
  ];

  static Iterable<Widget> _section(
    CustomCalendarController controller,
    CalendarAgendaSection section, {
    required bool first,
  }) sync* {
    final expanded = controller.expanded.contains(section.key);
    final limit = expanded ? null : section.limit;
    final shown = limit == null
        ? section.entries
        : section.entries.take(limit).toList();
    if (!first) yield const SizedBox(height: 20);
    yield _SectionHeader(section);
    yield const SizedBox(height: 8);
    for (final entry in shown) {
      yield CalendarEntryCard(
        entry,
        key: ValueKey('${section.key}/${entry.key}'),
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

/// The selected date, with its weekday set back beside it and how far it is
/// from today at the end.
class _SelectedDayTitle extends StatelessWidget {
  const _SelectedDayTitle(this.date);

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final days = date.difference(AppUtils.calendarDay(DateTime.now())).inDays;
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
  const _SectionHeader(this.section);

  final CalendarAgendaSection section;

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
          SizedBox.square(
            dimension: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.toneInk(section.tone),
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            section.label,
            style: TextStyle(
              color: colors.text,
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
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: CalendarEntryCard.minHeight),
      padding: padding,
      decoration: BoxDecoration(
        color: dark
            ? colors.mutedSurface
            : colors.mutedSurface.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(CalendarEntryCard.radius),
      ),
      child: child,
    );
  }
}
