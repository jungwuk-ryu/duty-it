import 'dart:async';

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/plans/duty_clash.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What of [month] one means to go to and has to work instead, until somebody
/// says that they know. A roster often comes out after the appointments were
/// made.
class ClashCard extends StatefulWidget {
  const ClashCard({super.key, required this.month});

  final DateTime month;

  @override
  State<ClashCard> createState() => _ClashCardState();
}

class _ClashCardState extends State<ClashCard> {
  static const _most = 3;

  final _space = Get.find<DutySpaceController>();
  late CustomCalendarController _month = _space.openMonth(widget.month);
  bool _showsAll = false;

  @override
  void didUpdateWidget(ClashCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (DateUtils.isSameMonth(oldWidget.month, widget.month)) return;
    final before = _month;
    _month = _space.openMonth(widget.month);
    _space.closeMonth(before);
    _showsAll = false;
  }

  @override
  void dispose() {
    _space.closeMonth(_month);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final seen = PlanBook.current?.seenClashes.value ?? const <String>{};
    final clashes = DutyClash.grouped([
      // Whoever bookmarked an event is told, even where the calendar leaves
      // events out. One whose deadline is in this month may be in another one.
      for (final entry in _month.everyEntry)
        if (OwnDays.clashOf(entry) case final clash?
            when clash.isAtWork &&
                DateUtils.isSameMonth(clash.day, widget.month) &&
                !seen.contains(clash.key))
          clash,
    ]);
    return AppAnimatedSize(
      child: clashes.isEmpty
          ? const SizedBox(width: double.infinity)
          : _card(clashes),
    );
  });

  Widget _card(List<List<DutyClash>> clashes) {
    // A single one more takes no more room than the way to it.
    final shown = _showsAll || clashes.length <= _most + 1
        ? clashes
        : clashes.take(_most);
    final hidden = clashes.length - shown.length;
    return DutyCard(
      title: clashes.length == 1
          ? '근무와 겹치는 일정이 있어요'
          : '근무와 겹치는 일정이 ${clashes.length}개 있어요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final clash in shown)
            RecordLink(
              leading: DutyTile(clash.first.type),
              title: clash.first.entry.title,
              note: '${_when(clash)} · ${clash.first.words}',
              onTap: () => _open(clash.first),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              DutyCardButton(
                icon: Icons.check_rounded,
                label: '확인했어요',
                // Those that are still hidden come up next.
                onTap: () => PlanBook.current?.seeClashes([
                  for (final clash in shown)
                    for (final one in clash) one.key,
                ]),
              ),
              if (hidden > 0)
                DutyCardButton(
                  icon: Icons.expand_more_rounded,
                  label: '$hidden개 더 보기',
                  onTap: () => setState(() => _showsAll = true),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Its day, or the event itself where that day does not show it.
  void _open(DutyClash clash) {
    if (clash.entry.event case final event?
        when !Get.find<CalendarViewController>().layers.eventDays) {
      final eventRx = event.obs;
      EventDetailView.open(
        context,
        eventRx: eventRx,
        posterHeroTag: ('clash', ObjectKey(eventRx)),
        onBookmarkTap: () =>
            Get.find<HomeViewController>().onBookmarkButtonClick(eventRx),
      );
    } else {
      unawaited(DutyDaySheet.show(context, clash.day));
    }
  }

  /// The days, and the time where there is only one of them. The month is the
  /// one above.
  static String _when(List<DutyClash> clash) {
    final days = {for (final one in clash) one.plan.day}.toList();
    if (days.length > 1) return DutyWords.dayList(days);
    final plan = clash.first.plan;
    if (plan.nights > 0) return DutyWords.span(plan.day, plan.lastDay);
    final day = '${plan.day.day}일 ${DutyWords.weekday(plan.day)}';
    return switch (plan.start) {
      final start? => '$day ${DutyWords.clock(start)}',
      null => day,
    };
  }
}
