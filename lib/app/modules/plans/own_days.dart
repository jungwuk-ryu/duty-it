import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_fit.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:get/get.dart';

/// What else somebody has on a day, null where that is not known.
typedef OthersOn = List<OtherPlan>? Function(DateTime day);

/// What the app knows of somebody's own days, for appointments and events to
/// be held against.
abstract final class OwnDays {
  static DutySpaceController? get _space =>
      Get.isRegistered<DutySpaceController>()
      ? Get.find<DutySpaceController>()
      : null;

  static DateTime _now() =>
      _space?.readNow() ?? DateTime.now().toUtc().seoulWallTime;

  static DateTime today() => AppUtils.calendarDay(_now());

  /// Their duties, if they have any, the friends who are off with them, and
  /// the [others] a place has read for itself.
  static PlanFit fit({OthersOn others = _unknown}) {
    final now = _now();
    final store = DutyStore.current;
    if (store == null || !store.isNurse) {
      return PlanFit(now: now, others: others);
    }
    final roster = store.roster.value;
    final friends = switch (FriendService.current) {
      final service? when service.isOffered.value => service.book.value,
      _ => null,
    };
    final together = friends == null
        ? null
        : Together(now: now, roster: roster, rosters: friends.rosters);
    return PlanFit(
      now: now,
      roster: roster,
      timing: store.timing.value,
      offToo: (day) => [
        for (final friend
            in together?.meetingOn(day, friends!.friends).whole ?? const [])
          friend.name,
      ],
      others: others,
    );
  }

  static List<OtherPlan>? _unknown(DateTime day) => null;

  /// The store with somebody's duties, null where they have not entered any.
  static DutyStore? get _duties => switch (DutyStore.current) {
    final store? when store.isNurse && store.hasDuties => store,
    _ => null,
  };

  /// What the duties alone say of [event], for a list of many. Null for
  /// somebody who has none.
  static EventFit? fitOf(Event event) => switch (_duties) {
    final store? => EventFit.of(
      event,
      PlanFit(
        now: _now(),
        roster: store.roster.value,
        timing: store.timing.value,
      ),
    ),
    null => null,
  };

  /// What all there is to know says of [event], for its own page. [others] are
  /// null until [besides] has found them.
  static EventFit? fullFitOf(Event event, OthersOn? others) => EventFit.of(
    event,
    _duties == null
        ? PlanFit(now: _now(), others: others ?? _unknown)
        : fit(others: others ?? _unknown),
  );

  /// Those of [entries] that are one's own, as a [PlanFit] takes them. Unless
  /// [isAll], a day without any may well have one that is not known: nobody
  /// should be told a day is free that is not.
  static OthersOn othersAmong(
    Iterable<CalendarEntry> entries, {
    required bool isAll,
  }) => (day) {
    final onDay = [
      for (final entry in entries)
        if (entry.type.isOwn && entry.includesDay(day))
          (
            title: entry.title,
            from: _wallTime(entry, entry.startDate),
            to: _wallTime(entry, entry.endDate),
            isAllDay: entry.isAllDay,
          ),
    ];
    return onDay.isEmpty && !isAll ? null : onDay;
  };

  /// The phone tells the hours of its own time zone.
  static DateTime _wallTime(CalendarEntry entry, DateTime time) =>
      entry.deviceEventId == null || entry.isAllDay
      ? time
      : time.toUtc().seoulWallTime;

  /// It takes some duties in the phone's calendar to tell that they are.
  static const _around = 10;

  /// What else is on while [event] is, as far as the phone and the app know.
  static Future<OthersOn> besides(Event event, Plan plan) async {
    final first = plan.day;
    final last = plan.lastDay;
    final onPhone = Get.isRegistered<CalendarViewController>()
        ? await Get.find<CalendarViewController>().readDeviceEvents(
            DateTime(first.year, first.month, first.day - _around),
            DateTime(last.year, last.month, last.day + 1 + _around),
          )
        : null;
    // Its own copy in the phone's calendar is no other appointment, whoever
    // put it there.
    final copy = onPhone == null || onPhone.isEmpty
        ? null
        : Get.find<CalendarService>().getRegisteredEventId('${event.id}');
    final title = event.title.trim();
    final others = [
      for (final other in onPhone ?? const <dcp.Event>[])
        if (other.eventId != copy &&
            other.title.trim() != title &&
            other.status != dcp.EventStatus.canceled)
          other,
    ];
    final duties = _space?.lookAt(others).duties ?? const {};
    return othersAmong([
      ...CustomCalendarController.knownEntries(),
      for (final other in others)
        if (!duties.contains(other.instanceId))
          CalendarEntry.forDeviceEvent(other),
    ], isAll: onPhone != null);
  }
}
