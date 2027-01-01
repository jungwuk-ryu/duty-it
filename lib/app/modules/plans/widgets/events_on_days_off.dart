import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/extensions/host_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/plans/plan_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/day_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/plans/controllers/upcoming_events_controller.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_line.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The next events on days off, under the calendar. Takes no room where there
/// are none.
class EventsOnDaysOff extends StatefulWidget {
  const EventsOnDaysOff({super.key, required this.now});

  /// Korea's wall clock.
  final DateTime now;

  @override
  State<EventsOnDaysOff> createState() => _EventsOnDaysOffState();
}

/// One of them, and what else was on then when it was found.
typedef _Found = ({Rx<Event> event, OthersOn others});

class _EventsOnDaysOffState extends State<EventsOnDaysOff> {
  /// So many get a row at first, and with each tap for more.
  static const _few = 2;
  static const _step = 5;

  final _upcoming = Get.isRegistered<UpcomingEventsController>()
      ? Get.find<UpcomingEventsController>()
      : null;
  final List<StreamSubscription<Object?>> _listening = [];

  /// Those to show, and one more if there is any.
  List<_Found> _found = const [];
  var _most = _few;
  var _looks = 0;
  Timer? _soon;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    final upcoming = _upcoming;
    if (upcoming == null) return;
    // Filling in a month changes the roster many times over.
    void look(Object? _) {
      _soon?.cancel();
      _soon = Timer(const Duration(milliseconds: 400), _look);
    }

    _listening.addAll([
      upcoming.events.listen((_) => unawaited(_look())),
      if (DutyStore.current case final store?) store.roster.listen(look),
      if (PlanBook.current case final book?) book.kept.listen(look),
      if (Get.isRegistered<CalendarService>())
        Get.find<CalendarService>().revision.listen(look),
    ]);
    _refresh();
  }

  @override
  void didUpdateWidget(EventsOnDaysOff oldWidget) {
    super.didUpdateWidget(oldWidget);
    final (now, before) = (widget.now, oldWidget.now);
    if (now.hour != before.hour || !DateUtils.isSameDay(now, before)) {
      _refresh();
    }
  }

  @override
  void dispose() {
    _soon?.cancel();
    _lifecycle.dispose();
    for (final listener in _listening) {
      unawaited(listener.cancel());
    }
    super.dispose();
  }

  /// Others may have begun, closed or been put into the phone's calendar.
  void _refresh() {
    final upcoming = _upcoming;
    if (upcoming == null) return;
    upcoming.ensureFresh();
    unawaited(_look());
  }

  /// Nobody can go who has something else on, which the phone may know of.
  Future<void> _look() async {
    final look = ++_looks;
    final found = <_Found>[];
    for (final event in [...?_upcoming?.events]) {
      if (found.length > _most) break;
      final fit = OwnDays.dayOffFitOf(event.value);
      if (fit == null) continue;
      final others = await OwnDays.besides(event.value, fit.plan);
      if (!mounted || look != _looks) return;
      if (OwnDays.dayOffFitOf(event.value, others: others) == null) continue;
      found.add((event: event, others: others));
    }
    setState(() => _found = found);
  }

  void _showMore() {
    _most += _step;
    unawaited(_look());
  }

  @override
  Widget build(BuildContext context) => AppAnimatedSize(
    child: _found.isEmpty ? const SizedBox(width: double.infinity) : _card(),
  );

  Widget _card() => Obx(() {
    // The roster may have changed since.
    final fits = [
      for (final (:event, :others) in _found)
        if (OwnDays.dayOffFitOf(event.value, others: others) case final fit?)
          (event: event, fit: fit),
    ];
    if (fits.isEmpty) return const SizedBox(width: double.infinity);
    return RecordSection(
      title: '오프에 갈 수 있는 행사',
      aside: '전체 행사',
      onAside: _showAll,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
      children: [
        for (final (index, (:event, :fit)) in fits.take(_most).indexed) ...[
          if (index > 0)
            Divider(height: 1, thickness: 1, color: context.colors.border),
          _EventRow(
            event.value,
            fit,
            onTap: () => _open(event),
            onBookmark: () => unawaited(_bookmark(event)),
          ),
        ],
        if (fits.length > _most)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DutyCardButton(
                icon: Icons.expand_more_rounded,
                label: '더 보기',
                onTap: _showMore,
              ),
            ),
          ),
      ],
    );
  });

  static void _showAll() {
    Get.find<HomeViewController>().showEventFeed();
    Get.find<MainViewController>().changeTab(0);
  }

  void _open(Rx<Event> event) => EventDetailView.open(
    context,
    eventRx: event,
    posterHeroTag: ('day off', ObjectKey(event)),
    onBookmarkTap: () =>
        Get.find<HomeViewController>().onBookmarkButtonClick(event),
  );

  static Future<void> _bookmark(Rx<Event> event) async {
    unawaited(HapticFeedback.mediumImpact());
    final was = event.value.isBookmarked;
    await Get.find<HomeViewController>().onBookmarkButtonClick(event);
    if (was || !event.value.isBookmarked) return;
    final calendar = Get.find<CalendarViewController>();
    // A roster leaves events out until somebody wants them in it.
    if (calendar.layers.eventDays) return;
    AppUtils.showSnackBar(
      '북마크에 담았어요',
      duration: const Duration(seconds: 5),
      mainButton: SnackAction(
        label: '달력에도 보기',
        onTap: () {
          unawaited(Get.closeCurrentSnackbar());
          if (calendar.layers.eventDays) return;
          calendar.toggleLayer(CalendarLayer.eventDays);
        },
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(
    this.event,
    this.fit, {
    required this.onTap,
    required this.onBookmark,
  });

  final Event event;
  final EventFit fit;
  final VoidCallback onTap;
  final VoidCallback onBookmark;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final plan = fit.plan;
    final day = switch (fit.kind) {
      EventFitKind.wished => '희망 오프',
      _ when plan.nights > 0 => '${plan.nights + 1}일 모두 쉬는 날',
      _ => DutyStore.current!.roster.value.typeOn(plan.day)!.name,
    };
    final closes = event.recruitmentEndAt?.seoulWallTime;
    final facts = [
      if (plan.nights > 0)
        PlanWords.length(plan.nights)
      else if (plan.start case final start?)
        DutyWords.clock(start),
      compactEventTypeName(event.typeName),
      // Those who sign up too late stay at home.
      if (closes != null)
        '${DutyWords.shortDate(closes)}까지 신청'
      else
        ?event.host.knownName,
    ].join(' · ');
    return DayRow(
      day: plan.day,
      today: OwnDays.today(),
      hasMonth: true,
      mark: FitWords(
        day,
        icon: Icons.eco_outlined,
        ink: duty.ok,
        surface: duty.okSurface,
      ),
      title: event.title,
      titleLines: 2,
      spoken: [day, event.title, facts],
      onTap: onTap,
      trailing: _BookmarkButton(
        event.title,
        isOn: event.isBookmarked,
        onTap: onBookmark,
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Text(
          AppUtils.keepWords(facts),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 13,
            height: 1.45,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _BookmarkButton extends StatelessWidget {
  const _BookmarkButton(this.title, {required this.isOn, required this.onTap});

  final String title;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      toggled: isOn,
      label: '$title 북마크',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: isOn ? colors.text : colors.mutedSurface,
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 44,
            child: Icon(
              isOn ? Icons.check_rounded : Icons.add_rounded,
              size: 20,
              color: isOn ? colors.canvas : colors.text,
            ),
          ),
        ),
      ),
    );
  }
}
