import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_ribbon.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_section.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_calendar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_chip.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/size_reporter.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The home of the duty space: how long until the next duty, and the roster by
/// the month.
class DutyCalendarView extends StatefulWidget {
  const DutyCalendarView({super.key});

  @override
  State<DutyCalendarView> createState() => _DutyCalendarViewState();
}

class _DutyCalendarViewState extends State<DutyCalendarView> {
  static const _cardTop = 6.0;
  static const _cardBottom = 16.0;

  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  final _calendar = Get.find<CalendarViewController>();
  final _scroll = ScrollController();
  late final List<StreamSubscription<Object?>> _listening;
  double _cardHeight = 76;

  @override
  void initState() {
    super.initState();
    _space.scrollToTop = _scrollToTop;
    _space.isCardAway.value = false;
    _scroll.addListener(_noticeCard);
    _listening = [
      _space.isPainting.listen((on) {
        // The whole month has to be in reach of the brush.
        if (on) _scrollTo(_cardTop + _cardHeight + _cardBottom - 4);
      }),
      _space.requestedDay.listen((_) => _openRequested()),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) => _openRequested());
  }

  void _openRequested() {
    final day = _space.requestedDay.value;
    if (day == null || !mounted) return;
    _space.requestedDay.value = null;
    // One day at a time. The last one may be on its way out already, so this
    // counts pages rather than asking whether it is still there.
    if (ModalRoute.of(context) case final page?) {
      Navigator.of(context).popUntil((route) => route == page);
    }
    _openDay(day);
  }

  @override
  void dispose() {
    if (_space.scrollToTop == _scrollToTop) _space.scrollToTop = null;
    for (final subscription in _listening) {
      unawaited(subscription.cancel());
    }
    _scroll.dispose();
    super.dispose();
  }

  void _noticeCard() {
    final away = _scroll.offset > _cardTop + _cardHeight - 12;
    if (_space.isCardAway.value != away) _space.isCardAway.value = away;
  }

  void _scrollToTop() {
    _scrollTo(0);
    _calendar.showToday();
  }

  void _scrollTo(double offset) {
    if (!_scroll.hasClients) return;
    final target = math.min(offset, _scroll.position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openDay(DateTime day) => unawaited(DutyDaySheet.show(context, day));

  void _onHint(DutyHint hint, DutyNow state, DateTime now) {
    final shift = state.endedJustNow ?? state.current;
    switch (hint) {
      case DutyHint.setCommute:
        unawaited(DutyTimingSheet.show(context));
      case DutyHint.logLeaving when shift != null:
        final written = _store.roster.value.dayOf(shift.day).overtimeMinutes;
        final late = now.difference(shift.end).inMinutes;
        _store.setOvertime(
          shift.day,
          written != null
              ? null
              : late < 5
              ? 0
              : late,
        );
      case DutyHint.logMeal when shift != null:
        final skipped = _store.roster.value.dayOf(shift.day).mealSkipped;
        _store.setMealSkipped(shift.day, !skipped);
      case _:
    }
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final roster = _store.roster.value;
      final timing = _store.timing.value;
      final state = DutyNow.at(now, roster, timing: timing);
      final painting = _space.isPainting.value;
      final folded = _store.cardFolded.value;
      return CustomScrollView(
        controller: _scroll,
        slivers: [
          DuitTopAppBarSliver(
            child: HomeAppBar(
              section: '근무',
              middle: _space.isCardAway.value
                  ? NextDutyChip(now: now, state: state, onTap: _scrollToTop)
                  : DutySyncChip.of(context),
            ),
          ),
          SliverToBoxAdapter(
            child: AdaptiveContent(
              maxWidth: 640,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      12,
                      _cardTop,
                      12,
                      _cardBottom,
                    ),
                    child: SizeReporter(
                      onHeight: (height) => _cardHeight = height,
                      child: NextDutyCard(
                        now: now,
                        state: state,
                        ribbon: DutyRibbon.at(now, roster, timing: timing),
                        folded: folded,
                        onFold: _store.saveCardFolded,
                        onHint: (hint) => _onHint(hint, state, now),
                        fill: (
                          icon: Icons.brush_rounded,
                          label: '근무표 채우기',
                          shortLabel: '채우기',
                          onTap: _space.startPainting,
                        ),
                      ),
                    ),
                  ),
                  DutyCalendar(
                    today: AppUtils.calendarDay(now),
                    onDay: _openDay,
                  ),
                  if (!painting) ...[
                    ..._cards(roster, now),
                    const CandidacySection(),
                  ],
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 24,
            ),
          ),
        ],
      );
    }),
  );

  /// What the month on screen still needs.
  List<Widget> _cards(DutyRoster roster, DateTime now) {
    final month = _calendar.currentDate;
    final next = DateTime.utc(now.year, now.month + 1);
    return [
      if (FirstRosterCard.isFor(roster))
        const FirstRosterCard()
      else if (!roster.hasMonth(month))
        EmptyMonthCard(month: month, now: now)
      else if (DateUtils.isSameMonth(month, now))
        if (roster.hasMonth(next))
          MonthAheadCard(month: next)
        else
          NextMonthCard(month: next, now: now),
    ];
  }
}
