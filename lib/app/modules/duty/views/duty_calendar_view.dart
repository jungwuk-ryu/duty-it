import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_ribbon.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_section.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_sight.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_calendar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_chip.dart';
import 'package:duty_it/app/modules/duty/widgets/phone_calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/plans/widgets/clash_card.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/modules/start/widgets/guide_starter.dart';
import 'package:duty_it/app/modules/start/widgets/sample_mark.dart';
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
          if (step == GuideStep.duties) _scrollTo(0);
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
    final before = (_isWide, _hasColumn);
    _isWide = AdaptiveLayout.isWideWindow(context);
    _hasColumn = AdaptiveLayout.hasColumn(context);
    if (before == (_isWide, _hasColumn)) return;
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

  /// The whole month has to be in reach of the brush.
  void _reachMonth() {
    if (!_isWide) {
      _scrollTo(_cardTop + _cardHeight + _cardBottom - _air);
    } else if (!_hasColumn) {
      // Above the brushes, once they are there.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        if (_placeOf(_calendarKey) case final calendar?) {
          _scrollTo(
            math.max(
              _scroll.offset,
              math.min(calendar.atFoot + 6, calendar.atTop - _air),
            ),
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
      _hasColumn || _isWide && MediaQuery.sizeOf(context).height >= 960;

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
    _scrollTo(0);
    if (_hasColumn) _scrollTo(0, _calendarScroll);
    _calendar.showToday();
  }

  void _scrollTo(double offset, [ScrollController? controller]) {
    final scroll = controller ?? _scroll;
    if (!scroll.hasClients) return;
    final target = math.min(offset, scroll.position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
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

  // ---------- In sight while the calendar is decorated ----------

  final _calendarKey = GlobalKey();

  /// Between the bar on top, which blurs what is right under it, and the name
  /// of the month. With any more the card over the month would show.
  static const _air = _cardBottom;

  ScrollController get _calendarsPage => _hasColumn ? _calendarScroll : _scroll;

  /// Where the calendar's page has to be for something to stand right under
  /// the bar on top, and right over the tools at the foot.
  ({double atTop, double atFoot})? _placeOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final page = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || page is! RenderBox) return null;
    final at =
        box.localToGlobal(Offset.zero, ancestor: page).dy +
        _calendarsPage.offset;
    final foot = page.size.height - MediaQuery.paddingOf(context).bottom;
    return (
      atTop: at - DuitTopAppBarSliver.extentOf(context),
      atFoot: at + box.size.height - foot,
    );
  }

  /// Scrolls to what is worked on, if it is not between the bar on top and the
  /// tools at the foot.
  @override
  void seeDecor(DecorController decor) {
    if (!_calendarsPage.hasClients) return;
    final calendar = _placeOf(_calendarKey);
    if (calendar == null) return;
    var target = calendar.atTop - _air;
    switch (decor.tool.value) {
      case DecorTool.paper:
        // The ground of a scene is at the calendar's foot.
        if (decor.decor.sceneOf(decor.month) != null) {
          target = math.max(target, calendar.atFoot + 18);
        }
      case DecorTool.text when decor.writesTitle.value:
        break;
      case DecorTool.dDay:
        if (_isWide) continue day;
        if (_placeOf(decor.countKey) case final count?) {
          target = math.max(target, count.atFoot + 12);
        }
        continue day;
      day:
      case _:
        if (_placeOf(decor.frameKey) case final frame?) {
          target = math.max(target, frame.atFoot + 12);
          target = math.min(target, frame.atTop - 40);
        }
    }
    _scrollTo(math.max(0, target), _calendarsPage);
  }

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
        if (DiaryBook.current?.lastDuty(now) case final duty?) {
          unawaited(
            DiaryPageSheet.show(context, (
              role: DiaryRole.nurse,
              day: duty.day,
            )),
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
          key: _calendarKey,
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
        final foot = SliverPadding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + 24,
          ),
        );
        return SheetRoom(
          hasColumn: _hasColumn,
          child: _hasColumn
              ? _besideColumn(
                  context,
                  chip: chip,
                  calendar: calendar,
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
                          if (decorating?.hasDDay ?? false)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: DDayCard.beside(onDay: _onDay),
                            ),
                          ...cards,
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
                              offer,
                              calendar,
                              if (!isWorkedOn) ...cards,
                            ],
                          ),
                        ),
                      ),
                    foot,
                  ],
                ),
        );
      }),
    ),
  );

  // ---------- In a wide window ----------

  /// The calendar stands still at the left, and everything else goes by beside
  /// it.
  Widget _besideColumn(
    BuildContext context, {
    required Widget? chip,
    required Widget calendar,
    required List<Widget> column,
  }) {
    const width = SheetColumn.width;
    final top = DuitTopAppBarSliver.extentOf(context);
    return Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              // Makes room for the brushes as they come up.
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: MediaQuery.paddingOf(context).bottom),
                duration: DuoMotion.durationOf(context),
                curve: DuoMotion.curve,
                builder: (context, bottom, _) => CustomScrollView(
                  controller: _calendarScroll,
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.only(top: top + _cardTop),
                    ),
                    _fitted(context, calendar, foot: bottom + 12),
                    SliverPadding(padding: EdgeInsets.only(bottom: bottom)),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: width,
              child: SheetColumn(
                isCovered: decorating?.isOn.value ?? false,
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    // For its blur over what goes by. The bar itself spans
                    // the page.
                    const DuitTopAppBarSliver(child: SizedBox.shrink()),
                    ...column,
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top,
              16,
              0,
            ),
            child: HomeAppBar(
              section: '근무',
              middle: chip == null
                  ? null
                  : Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        // Over the column, up to the buttons.
                        width: width - 14 - 26 - DuitAppBarActions.extent * 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: chip,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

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
              least,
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
    final next = DateTime.utc(now.year, now.month + 1);
    return [
      if (roster.hasMonth(month)) ClashCard(month: month),
      if (!_store.setup.value.isOver)
        SetupCard(now: now)
      // It came to this phone after the rest was set up.
      else if (WakeOfferCard.isDue(roster, now))
        const WakeOfferCard(),
      if (!roster.hasMonth(month))
        EmptyMonthCard(month: month, now: now)
      else if (DateUtils.isSameMonth(month, now))
        if (roster.hasMonth(next))
          MonthAheadCard(month: next)
        else
          NextMonthCard(month: next, now: now),
    ];
  }
}
