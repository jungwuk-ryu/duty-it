import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/open_months.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_beside.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_filter_bar.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_months.dart';
import 'package:duty_it/app/modules/calendar/widgets/deadline_section.dart';
import 'package:duty_it/app/modules/calendar/widgets/next_date_card.dart';
import 'package:duty_it/app/modules/calendar/widgets/open_month.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_section.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_foot.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_icon.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_sight.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/modules/diary/widgets/practice_diary.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_circle.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_invitation.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_bar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_section.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/modules/start/widgets/guide_starter.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The calendar of somebody without a roster: events, recruitments and jobs by
/// the month, and what the chosen day has right under it, on one page. The
/// paper it is decorated with goes as far as the month does.
class CalendarView extends StatefulWidget {
  const CalendarView({super.key});

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> with DecorSight {
  final _calendar = Get.find<CalendarViewController>();
  final _months = OpenMonths();

  /// Of the page, or of what is beside the calendar.
  final _scroll = ScrollController();

  /// Of a calendar that stands by itself.
  final _calendarScroll = ScrollController();
  var _isBeside = false;

  /// A phone shows a day in a sheet, as the calendar with a roster does.
  /// Beside the calendar it is there at all times.
  final _space = Get.isRegistered<DutySpaceController>()
      ? Get.find<DutySpaceController>()
      : null;
  StreamSubscription<DateTime?>? _asked;

  @override
  void initState() {
    super.initState();
    _calendar.scrollToTop = _scrollToTop;
    _asked = _space?.requestedDay.listen((_) => _openRequested());
    WidgetsBinding.instance.addPostFrameCallback((_) => _openRequested());
  }

  void _openRequested() {
    final day = _space?.requestedDay.value;
    if (day == null || !mounted) return;
    _space!.requestedDay.value = null;
    // One day at a time.
    if (ModalRoute.of(context) case final page?) {
      Navigator.of(context).popUntil((route) => route == page);
    }
    _openDay(day);
  }

  @override
  void dispose() {
    unawaited(_asked?.cancel());
    if (_calendar.scrollToTop == _scrollToTop) _calendar.scrollToTop = null;
    _scroll.dispose();
    _calendarScroll.dispose();
    super.dispose();
    // What still shows them goes first.
    _months.dispose();
  }

  @override
  ScrollController get calendarsPage => _isBeside ? _calendarScroll : _scroll;

  @override
  bool get countsOnCalendar => !_isBeside;

  void _scrollToTop() => _show(DateTime.now());

  /// Opens a [day] that may be out of sight.
  void _openDay(DateTime day) {
    if (_space != null && !_isBeside) {
      unawaited(DutyDaySheet.show(context, day));
    } else {
      _show(day);
    }
  }

  void _show(DateTime day) {
    scrollTo(0, _scroll);
    scrollTo(0, _calendarScroll);
    _calendar.showDay(day, animate: !MediaQuery.disableAnimationsOf(context));
  }

  void _onDay(DateTime day) => decorating?.isOn.value ?? false
      ? decorating!.choose(day)
      : _space != null && !_isBeside
      ? _openDay(day)
      : _calendar.showDay(
          day,
          animate: !MediaQuery.disableAnimationsOf(context),
        );

  // ---------- The sizes ----------

  /// What is around the month on the first screen of a phone: the card with the
  /// next date over it, and the head of what comes after.
  static const _around = NextDateCard.height + 22 + 40;

  /// The least of the chosen day that is there where it has no sheet: its
  /// date, and the first thing it has.
  static const _peek = 148.0;

  /// How the page is divided where there is room for the calendar and the day
  /// beside each other, null where there is not. A whole column needs no more
  /// than that.
  ({double calendar, double gap})? _splitOf(double width) {
    final layout = DuoLayoutData.of(context);
    final scale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    final fold = layout.verticalFold;
    if (fold == null && width < 840 * scale) return null;
    final gap = fold == null ? 12.0 : fold.width + 12;
    final calendar = fold == null
        ? (width - gap) * .56
        : fold.left - layout.contentBounds.left;
    return calendar >= 292 * scale && width - calendar - gap >= 264 * scale
        ? (calendar: calendar, gap: gap)
        : null;
  }

  /// What the window leaves for the weeks of a month. It does not depend on
  /// what is on the calendar of a phone, whose weeks are to stay where they
  /// are while it is decorated.
  double _roomFor({required double width, required bool isBeside}) {
    final MediaQueryData(:size, :viewPadding) = MediaQuery.of(context);
    final hasBar =
        !AdaptiveLayout.useNavigationRail(size) &&
        DuoLayoutData.of(context).verticalBarEdge == null;
    final foot = hasBar
        ? MainTabBar.extent + 14 + math.min(16, viewPadding.bottom)
        : viewPadding.bottom;
    final head =
        DuitTopAppBarSliver.extentOf(context) +
        52 +
        22 * DutyGridMetrics.scaleOf(context);
    const filters = 48.0;
    var below = _space == null ? _peek : _around;
    if (isBeside) {
      final decor = decorating;
      final worn = decor != null && decor.isShown ? decor.decor : null;
      below =
          24 +
          (worn == null || worn.isEmpty ? 0 : 52) +
          (worn?.titleOf(decor!.month) == null
              ? 0
              : MonthTitleTape.heightOf(context)) +
          (worn?.sceneOf(decor!.month) == null
              ? 0
              : PixelSceneView.clearHeight(
                  context,
                  width - 2 * CalendarPaper.side,
                ));
    }
    return size.height - foot - head - filters - below;
  }

  // ---------- The parts ----------

  @override
  Widget build(BuildContext context) => GuideStarter(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final hasColumn = AdaptiveLayout.hasColumn(context);
        final split = hasColumn ? null : _splitOf(width);
        _isBeside = hasColumn || split != null;
        return SheetRoom(
          hasColumn: hasColumn,
          child: _isBeside
              ? _besideDay(
                  split: split,
                  width: split?.calendar ?? width - SheetColumn.width,
                )
              : _onePage(width),
        );
      },
    ),
  );

  Widget _onePage(double width) => CustomScrollView(
    controller: _scroll,
    slivers: [
      const DuitTopAppBarSliver(child: HomeAppBar()),
      SliverToBoxAdapter(
        child: AdaptiveContent(
          maxWidth: 640,
          screenLeft: DuoLayoutData.of(context).contentBounds.left,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_space != null)
                NextDateCard(onDay: _openDay)
              else
                const SizedBox(height: 4),
              const DutyInvitation(below: 8),
              _calendarOf(width, isBeside: false),
              const SizedBox(height: 4),
              _AtRest(child: _space == null ? _day : _notice),
              if (decorating != null) DDayCard(onDay: _openDay),
              _AtRest(child: Column(children: _rest)),
            ],
          ),
        ),
      ),
      _foot,
    ],
  );

  Widget _besideDay({
    required ({double calendar, double gap})? split,
    required double width,
  }) => _whileDecorated(
    () => CalendarBeside(
      bar: const HomeAppBar(),
      split: split,
      isCovered: split == null && (decorating?.isOn.value ?? false),
      calendarScroll: _calendarScroll,
      calendar: (_, _) =>
          SliverToBoxAdapter(child: _calendarOf(width, isBeside: true)),
      scroll: _scroll,
      column: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_space != null)
                NextDateCard(
                  onDay: _show,
                  margin: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                )
              else
                const SizedBox(height: 6),
              const DutyInvitation(),
              _day,
              if (decorating?.hasDDay ?? false)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: DDayCard.beside(onDay: _show),
                ),
              ..._rest,
            ],
          ),
        ),
        _foot,
      ],
    ),
  );

  Widget get _foot => SliverPadding(
    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
  );

  Widget _calendarOf(double width, {required bool isBeside}) => CalendarPaper(
    key: calendarKey,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperInset(
          child: DutyMonthBar(
            today: AppUtils.calendarDay(DateTime.now()),
            choosesDay: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isBeside && _space != null) const _AddButton(),
                const _DecorButton(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Builder(
          builder: (context) => Padding(
            padding: EdgeInsets.symmetric(
              horizontal: CalendarPaper.marginOf(context),
            ),
            child: DutyWeekdays(isLarge: AdaptiveLayout.hasColumn(context)),
          ),
        ),
        const SizedBox(height: 2),
        _whileDecorated(
          () => CalendarMonths(
            months: _months,
            room: _roomFor(width: width, isBeside: isBeside),
            mostRows: isBeside ? null : 3,
            onDay: _onDay,
          ),
          // Only beside the day are the weeks higher or lower for what the
          // month is decorated with.
          isWatched: isBeside,
        ),
        const PaperInset(child: _AtRest(child: CalendarFilterBar())),
        const PaperInset(child: _CleanView()),
      ],
    ),
  );

  /// Builds again with what the calendar is decorated with, for as long as it
  /// can be.
  Widget _whileDecorated(Widget Function() builder, {bool isWatched = true}) =>
      isWatched && decorating != null ? Obx(builder) : builder();

  Widget get _day => Obx(
    () => OpenMonth(
      months: _months,
      month: _calendar.currentDate,
      builder: (_, month) => CalendarAgenda(controller: month),
    ),
  );

  Widget get _notice => Obx(
    () => OpenMonth(
      months: _months,
      month: _calendar.currentDate,
      builder: (_, month) => CalendarMonthNotice(month),
    ),
  );

  late final List<Widget> _rest = [
    const DeadlineSection(),
    const CandidacySection(),
    const WaitingSection(),
    PracticeDiary(day: () => _calendar.selectedDayIn(_calendar.currentDate)),
  ];
}

/// What gives its room to the month while that is decorated.
class _AtRest extends StatelessWidget {
  const _AtRest({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return child;
    return Obx(
      () => AppAnimatedSize(
        child: decor.isOn.value
            ? const SizedBox(width: double.infinity)
            : child,
      ),
    );
  }
}

/// Puts something down for the chosen day, as the button at the foot of a
/// roster does.
class _AddButton extends StatelessWidget {
  const _AddButton();

  @override
  Widget build(BuildContext context) {
    if (PlanBook.current == null) return const SizedBox.shrink();
    final decor = DecorController.current;
    return Obx(
      () => decor?.isOn.value ?? false
          ? const SizedBox.shrink()
          : BarCircle(
              label: '일정 넣기',
              onTap: () => unawaited(
                PlanSheet.add(
                  Navigator.of(context).context,
                  Get.find<CalendarViewController>().selectedDay,
                ),
              ),
              color: context.colors.text.withValues(alpha: .07),
              child: Icon(
                Icons.add_rounded,
                size: 21,
                color: context.colors.text,
              ),
            ),
    );
  }
}

class _DecorButton extends StatelessWidget {
  const _DecorButton();

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return const SizedBox.shrink();
    return Obx(
      () => !decor.isOffered || decor.isOn.value
          ? const SizedBox(width: 2)
          : BarCircle(
              label: '꾸미기',
              onTap: decor.start,
              color: context.colors.text,
              child: DecorIcon(
                DecorSign.item,
                size: 19,
                color: context.colors.canvas,
              ),
            ),
    );
  }
}

/// Shows the calendar without what is on it.
class _CleanView extends StatelessWidget {
  const _CleanView();

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return const SizedBox.shrink();
    return Obx(
      () => !decor.isOffered || decor.isOn.value || decor.decor.isEmpty
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: CleanViewButton(decor),
              ),
            ),
    );
  }
}
