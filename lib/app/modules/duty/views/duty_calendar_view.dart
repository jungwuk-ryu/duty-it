import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_ribbon.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_beside.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_section.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_sight.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_door.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_calendar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/days_off_together.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_chip.dart';
import 'package:duty_it/app/modules/duty/widgets/phone_calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/sample_mark.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/plans/widgets/clash_card.dart';
import 'package:duty_it/app/modules/plans/widgets/events_on_days_off.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/modules/start/widgets/guide_starter.dart';
import 'package:duty_it/app/modules/start/widgets/setup_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_offer_card.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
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

class _DutyCalendarViewState extends State<DutyCalendarView> with DecorSight {
  static const _cardTop = 6.0;
  static const _cardBottom = 16.0;

  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  final _calendar = Get.find<CalendarViewController>();

  /// Of the page, or of the column beside the calendar.
  final _scroll = ScrollController();

  /// Of a calendar that stands by itself.
  final _calendarScroll = ScrollController();
  late final List<StreamSubscription<Object?>> _listening;
  double _cardHeight = 76;

  /// Whether the window is wide, and whether it has a column beside the
  /// calendar as well.
  var _isWide = false;
  var _hasColumn = false;

  /// How a fold divides the page, with the calendar of a phone on the one side
  /// and everything else on the other.
  ({double calendar, double gap})? _split;

  bool get _isBeside => _hasColumn || _split != null;

  @override
  void initState() {
    super.initState();
    _space
      ..scrollToTop = _scrollToTop
      ..findCard = _findCard;
    _space.isCardAway.value = false;
    _scroll.addListener(_noticeCard);
    _listening = [
      _space.isPainting.listen((on) {
        if (!on) return;
        _closeSheets();
        _reachMonth();
      }),
      if (decorating case final decor?)
        decor.isOn.listen((on) {
          if (on) _closeSheets();
        }),
      _space.requestedDay.listen((_) => _openRequested()),
      if (_guide case final guide?)
        guide.step.listen((step) {
          // The next duty is counted down to on top.
          if (step == GuideStep.duties) scrollTo(0, _scroll);
        }),
    ];
    _guide?.leadToRoster = _showFirstRoster;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openRequested();
      // The brush may have been taken up on another tab.
      if (_space.isPainting.value) _reachMonth();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final before = (_isWide, _isBeside);
    _isWide = AdaptiveLayout.isWideWindow(context);
    _hasColumn = AdaptiveLayout.hasColumn(context);
    _split = CalendarBeside.aroundFold(context);
    if (before == (_isWide, _isBeside)) return;
    // Something else is scrolled now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _noticeCard();
    });
  }

  /// Beside the calendar of a wide window one can stay open while something
  /// else begins.
  void _closeSheets() {
    if (ModalRoute.of(context) case final page?) {
      Navigator.of(context).popUntil((route) => route == page);
    }
  }

  void _openRequested() {
    final day = _space.requestedDay.value;
    if (day == null || !mounted) return;
    _space.requestedDay.value = null;
    // One day at a time. The last one may be on its way out already, so this
    // counts pages rather than asking whether it is still there.
    _closeSheets();
    _openDay(day);
  }

  /// Where the card stands under the bar on top, and the month right below.
  double get _pastCard => _cardTop + _cardHeight;

  /// The whole month has to be in reach of the brush.
  void _reachMonth() {
    if (_isBeside) {
      scrollTo(0, _calendarScroll);
    } else {
      // Above the brushes, once they and the room below are there.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        if (!_isWide) {
          scrollTo(_pastCard, _scroll);
        } else if (placeOf(calendarKey) case final calendar?) {
          scrollTo(
            math.max(
              _scroll.offset,
              math.min(calendar.atFoot + 6, calendar.atTop - DecorSight.air),
            ),
            _scroll,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    if (_space.scrollToTop == _scrollToTop) _space.scrollToTop = null;
    if (_space.findCard == _findCard) _space.findCard = null;
    if (_guide?.leadToRoster == _showFirstRoster) _guide?.leadToRoster = null;
    for (final subscription in _listening) {
      unawaited(subscription.cancel());
    }
    _scroll.dispose();
    _calendarScroll.dispose();
    super.dispose();
  }

  void _noticeCard() {
    final away = _scroll.offset > _cardTop + _cardHeight - 12;
    if (_space.isCardAway.value != away) _space.isCardAway.value = away;
  }

  final _guide = CalendarGuide.current;
  final _firstRosterKey = GlobalKey();

  /// Once the guide has made way for it.
  void _showFirstRoster() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final card = _firstRosterKey.currentContext;
    if (card == null || !card.mounted) return;
    unawaited(
      Scrollable.ensureVisible(
        card,
        alignment: .4,
        duration: DuoMotion.durationOf(card),
        curve: Curves.easeOutCubic,
      ),
    );
  });

  final _cardKey = GlobalKey();

  /// Whether there is room for all of the card at all times.
  bool get _staysOpen =>
      _isBeside || _isWide && MediaQuery.sizeOf(context).height >= 960;

  bool get _isFolded => !_staysOpen && _store.cardFolded.value;

  SkyPlace? _findCard() {
    final box = _cardKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || _space.isCardAway.value) {
      return null;
    }
    final isFolded = _isFolded;
    return (
      rect: box.localToGlobal(Offset.zero) & box.size,
      radius: NextDutyCard.radiusAt(isFolded ? 1 : 0),
      isFolded: isFolded,
    );
  }

  void _scrollToTop() {
    scrollTo(0, _scroll);
    if (_isBeside) scrollTo(0, _calendarScroll);
    _calendar.showToday();
  }

  void _openDay(DateTime day) => unawaited(DutyDaySheet.show(context, day));

  void _onDay(DateTime day) {
    if (_guide?.step.value == GuideStep.duties) _guide!.end();
    if (decorating?.isOn.value ?? false) {
      decorating!.choose(day);
    } else if (_space.openedDay.value != null) {
      // The one that is open beside the calendar turns to it.
      _space.openedDay.value = day;
    } else {
      _openDay(day);
    }
  }

  @override
  ScrollController get calendarsPage => _isBeside ? _calendarScroll : _scroll;

  @override
  bool get countsOnCalendar => !_isWide;

  /// How the alarms of this phone stand, null where it has none of ours.
  DutyAlarms? get _alarms {
    final keeper = WakeKeeper.current;
    final standing = keeper?.standing;
    if (keeper == null || standing == null) return null;
    return (
      plan: keeper.plan.value,
      standing: standing,
      trouble: keeper.trouble,
      isSettled: keeper.isSettled.value,
    );
  }

  void _onHint(DutyHint hint, DutyNow state, DateTime now) {
    final shift = state.endedJustNow ?? state.current;
    switch (hint) {
      case DutyHint.setCommute when !state.hasAlarms:
        unawaited(DutyTimingSheet.show(context));
      case DutyHint.alarmTrouble:
        unawaited(WakeCheckSheet.show(context));
      case DutyHint.setCommute ||
          DutyHint.wakeTime ||
          DutyHint.nap ||
          DutyHint.alarm ||
          DutyHint.alarmOff ||
          DutyHint.setAlarm ||
          DutyHint.noAlarm:
        unawaited(WakeSheet.show(context, alarm: state.alarm));
      case DutyHint.diary:
        if (DiaryBook.current case final book?) {
          unawaited(
            DiaryPageSheet.show(
              context,
              book.atHand(DiaryRole.nurse, now: now),
            ),
          );
        }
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
  Widget build(BuildContext context) => GuideStarter(
    child: DutyClock(
      builder: (context, now) => Obx(() {
        final isGuided = CalendarGuide.isOn;
        final isSample = _space.sample.value != null;
        final roster = _space.shownRoster;
        final timing = _store.timing.value;
        final diary = DiaryBook.current;
        final state = DutyNow.at(
          now,
          roster,
          timing: timing,
          wroteOn: diary?.role == DiaryRole.nurse
              ? (day) => diary?.find((role: DiaryRole.nurse, day: day)) != null
              : null,
          alarms: isSample ? null : _alarms,
        );
        final isWorkedOn =
            isGuided ||
            _space.isPainting.value ||
            (decorating?.isOn.value ?? false);
        final chip = _space.isCardAway.value
            ? NextDutyChip(now: now, state: state, onTap: _scrollToTop)
            : DutySyncChip.of(context);
        final card = SizeReporter(
          key: _cardKey,
          onHeight: (height) => _cardHeight = height,
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.passthrough,
            children: [
              NextDutyCard(
                now: now,
                state: state,
                ribbon: DutyRibbon.at(now, roster, timing: timing),
                folded: _isFolded,
                onFold: _staysOpen ? null : _store.saveCardFolded,
                // There is nothing to be done for a duty that is nobody's.
                onHint: (hint) {
                  if (!isSample) _onHint(hint, state, now);
                },
                fill: (
                  icon: Icons.brush_rounded,
                  label: '근무표 채우기',
                  shortLabel: '채우기',
                  onTap: _space.startPainting,
                ),
              ),
              if (isSample)
                const Positioned(top: -8, left: 20, child: SampleMark()),
            ],
          ),
        );
        final calendar = DutyCalendar(
          key: calendarKey,
          today: AppUtils.calendarDay(now),
          onDay: _onDay,
          fills: _isWide,
        );
        // Gives its room to the month while that is worked on.
        final offer = AppAnimatedSize(
          child: isWorkedOn
              ? const SizedBox(width: double.infinity)
              : const PhoneCalendarLine(below: 8),
        );
        final cards = [
          if (!isGuided) ...[
            ..._cards(_store.roster.value, now),
            const CandidacySection(),
          ],
        ];
        final footRoom = MediaQuery.paddingOf(context).bottom + 24;
        final foot = SliverPadding(padding: EdgeInsets.only(bottom: footRoom));
        return SheetRoom(
          hasColumn: _hasColumn,
          child: _isBeside
              ? CalendarBeside(
                  bar: _barOverColumn(chip),
                  split: _split,
                  calendarScroll: _calendarScroll,
                  calendar: (context, bottom) => _split == null
                      ? _fitted(context, calendar, foot: bottom + 12)
                      : SliverToBoxAdapter(child: calendar),
                  scroll: _scroll,
                  isCovered: _hasColumn && (decorating?.isOn.value ?? false),
                  column: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              12,
                              _cardTop,
                              12,
                              0,
                            ),
                            child: card,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: offer,
                          ),
                          if (_hasColumn && (decorating?.hasDDay ?? false))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: DDayCard.beside(onDay: _onDay),
                            ),
                          // The tools stand over them beside a fold.
                          if (_hasColumn || !isWorkedOn) ...cards,
                        ],
                      ),
                    ),
                    foot,
                  ],
                )
              : CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    DuitTopAppBarSliver(
                      child: HomeAppBar(section: '근무', middle: chip),
                    ),
                    if (_isWide) ...[
                      SliverToBoxAdapter(child: _besideDDay(context, card)),
                      SliverToBoxAdapter(child: roomAbove(gap: _cardBottom)),
                      SliverToBoxAdapter(child: offer),
                      _fitted(
                        context,
                        calendar,
                        foot: MediaQuery.viewPaddingOf(context).bottom + 18,
                      ),
                      if (!isWorkedOn)
                        SliverToBoxAdapter(
                          // Beside each other on an unfolded phone, too.
                          child: CardColumns(least: 280, children: cards),
                        ),
                    ] else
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
                                child: card,
                              ),
                              roomAbove(
                                gap: _cardBottom,
                                isPainted: _space.isPainting.value,
                              ),
                              offer,
                              calendar,
                              if (!isWorkedOn) ...cards,
                            ],
                          ),
                        ),
                      ),
                    if (!_isWide && isWorkedOn && !isGuided)
                      // Without the cards a tall screen has nothing to scroll,
                      // and the one on top would stop halfway under the bar.
                      SliverLayoutBuilder(
                        builder: (context, constraints) => SliverPadding(
                          padding: EdgeInsets.only(
                            bottom: math.max(
                              footRoom,
                              constraints.viewportMainAxisExtent +
                                  _pastCard -
                                  constraints.precedingScrollExtent,
                            ),
                          ),
                        ),
                      )
                    else
                      foot,
                  ],
                ),
        );
      }),
    ),
  );

  // ---------- In a wide window ----------

  /// The bar on top of both the calendar and its column. What it tells of the
  /// next duty stands over the column, up to the buttons.
  Widget _barOverColumn(Widget? chip) => HomeAppBar(
    section: '근무',
    middle: chip == null
        ? null
        : Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: switch (_split) {
                // Duo has the buttons down its side.
                _? =>
                  DuoLayoutData.of(context).besideFold!.right - 12 - 16 - 12,
                null =>
                  SheetColumn.width - 14 - 26 - DuitAppBarActions.extent * 2,
              },
              child: Align(alignment: Alignment.centerLeft, child: chip),
            ),
          ),
  );

  /// The [calendar] as high as there is room for between what is above it and
  /// the [foot] of the screen.
  Widget _fitted(
    BuildContext context,
    Widget calendar, {
    required double foot,
  }) {
    final least = DutyCalendar.leastHeightOf(context);
    // The keyboard is no reason for its weeks to be lower.
    final window = MediaQuery.sizeOf(context).height;
    return SliverLayoutBuilder(
      builder: (context, constraints) => SliverToBoxAdapter(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(
              least(constraints.crossAxisExtent),
              window - constraints.precedingScrollExtent - foot,
            ),
          ),
          child: calendar,
        ),
      ),
    );
  }

  /// The day somebody counts down to stands beside the next duty, as high as
  /// that.
  Widget _besideDDay(BuildContext context, Widget card) {
    const margin = EdgeInsets.fromLTRB(12, _cardTop, 12, _cardBottom);
    if (!(decorating?.hasDDay ?? false)) {
      return Padding(padding: margin, child: card);
    }
    final dDay = DDayCard.beside(onDay: _onDay);
    if (stacksForText(context)) {
      return Padding(
        padding: margin,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [card, dDay],
        ),
      );
    }
    return Padding(
      padding: margin,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final aside = constraints.maxWidth * .4;
          return Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(right: aside),
                child: card,
              ),
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: aside - 12,
                child: dDay,
              ),
            ],
          );
        },
      ),
    );
  }

  /// What the month on screen still needs.
  List<Widget> _cards(DutyRoster roster, DateTime now) {
    if (FirstRosterCard.isFor(roster)) {
      return [FirstRosterCard(key: _firstRosterKey)];
    }
    final month = _calendar.currentDate;
    final current = DateTime.utc(now.year, now.month);
    final next = DateTime.utc(now.year, now.month + 1);
    final isCurrentIn = roster.hasMonth(current);
    // This month comes before the next, whichever is looked at.
    final empty = !roster.hasMonth(month)
        ? month
        : isCurrentIn
        ? null
        : current;
    return [
      if (roster.hasMonth(month)) ClashCard(month: month),
      if (!_store.setup.value.isOver)
        SetupCard(now: now)
      // It came to this phone after the rest was set up.
      else if (WakeOfferCard.isDue(roster, now))
        const WakeOfferCard(),
      if (empty != null) EmptyMonthCard(month: empty, now: now),
      DiaryDoor(now: now),
      DaysOffTogether(now: now, roster: roster, asksForMine: empty == null),
      if (roster.hasMonth(next))
        MonthAheadCard(
          month: next,
          isOnScreen: DateUtils.isSameMonth(month, next),
        )
      else if (isCurrentIn && !DateUtils.isSameMonth(month, next))
        NextMonthCard(month: next, now: now),
      EventsOnDaysOff(now: now),
    ];
  }
}
