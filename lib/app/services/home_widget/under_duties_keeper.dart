import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/phone_look.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:duty_it/app/services/home_widget/widget_handover.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:get/get.dart';

/// Keeps what the widgets have under the duties: what the calendar shows there
/// of one's own, or the duties of a friend.
class UnderDutiesKeeper {
  UnderDutiesKeeper({
    required this._box,
    required this._store,
    required this._schedule,
    required this._currentUid,
    required this._readNow,
    required Future<bool> Function(Map<String, Object?> file) save,
  }) {
    _file = WidgetHandover(make: _make, save: save);
  }

  static const _choiceKey = 'underDuties';
  static const _bookmarksKey = 'underDutiesBookmarks';

  /// What was chosen is in there, so nothing is handed over before it is read.
  final Future<LocalBox> _box;
  final DutyStore? Function() _store;

  /// The bookmarks that are not over, once they have loaded.
  final Rxn<WidgetSchedule> _schedule;
  final String? Function() _currentUid;

  /// By Korea's wall clock.
  final DateTime Function() _readNow;
  late final WidgetHandover _file;

  final Rx<UnderDuties> choice = Rx(const UnderEntries());

  /// What the widgets have, for the app to show how they look.
  final Rxn<WidgetUnderDuties> shown = Rxn();

  List<StreamSubscription<Object?>> _phoneChanges = const [];

  /// The phone's own events as last read, and for which days. A brush over the
  /// roster is no reason to read them again.
  ({DateTime from, DateTime to, List<dcp.Event> events})? _phone;

  static X? _find<X>() => Get.isRegistered<X>() ? Get.find<X>() : null;

  /// Takes up what was chosen before.
  void recall(LocalBox box) =>
      choice.value = .fromValue(box.read<Object?>(_choiceKey));

  void follow() {
    stop();
    final store = _store();
    if (store == null) return;
    final settings = _find<AppSettingsService>();
    final phone = <RxInterface<Object?>>[
      ?_find<CalendarService>()?.revision,
      ?settings?.includeDeviceEvents.rxValue,
      ?settings?.hiddenDeviceCalendars.rxValue,
      ?settings?.shownDeviceCalendars.rxValue,
    ];
    _phoneChanges = [
      for (final source in phone) source.listen((_) => _phone = null),
    ];
    final candidacies = CandidacyBook.current;
    _file.follow([
      store.roster,
      choice,
      _schedule,
      ...phone,
      ?_find<DutySpaceController>()?.looks,
      ?settings?.rosterEventDays.rxValue,
      ?settings?.rosterRecruitment.rxValue,
      ?settings?.rosterJobs.rxValue,
      // Without a roster the calendar has other choices.
      store.settings,
      ?settings?.calendarEventDays.rxValue,
      ?settings?.calendarRecruitment.rxValue,
      ?settings?.calendarJobs.rxValue,
      ?PlanBook.current?.kept,
      ?candidacies?.candidacies,
      ?candidacies?.postings,
      ?FriendService.current?.book,
    ]);
  }

  void stop() {
    _file.stop();
    for (final changes in _phoneChanges) {
      unawaited(changes.cancel());
    }
    _phoneChanges = const [];
  }

  Future<void> refresh() => _file.refresh();

  /// The person is back, maybe from the phone's own calendar.
  Future<void> look() {
    _phone = null;
    return refresh();
  }

  /// The same, though the widgets should have it already.
  Future<void> again() {
    _phone = null;
    return _file.again();
  }

  Future<void> choose(UnderDuties next) async {
    choice.value = next;
    final box = await _box;
    final value = next.toValue();
    // Should it not last, the widgets still show it for now.
    unawaited(
      (value == null ? box.remove(_choiceKey) : box.write(_choiceKey, value))
          .catchError((_) {}),
    );
    await refresh();
  }

  /// Takes everything off that may belong to an account.
  Future<void> clear() async {
    final box = await _box;
    unawaited(box.remove(_bookmarksKey).catchError((_) {}));
    shown.value = const NothingUnderDuties();
    await _file.replace(const NothingUnderDuties().toJson());
  }

  Future<Map<String, Object?>?> _make() async {
    final box = await _box;
    final store = _store();
    if (store == null) return null;
    final roster = store.roster.value;
    final made = switch (choice.value) {
      UnderNothing() => const NothingUnderDuties(),
      UnderFriend(:final id) => _friend(id, roster),
      UnderEntries() => await _entries(roster, box),
    };
    shown.value = made;
    return made.toJson();
  }

  /// Nothing at all of somebody who is no friend any more, or shows no days:
  /// appointments were not asked for either.
  WidgetUnderDuties _friend(int id, DutyRoster roster) {
    final book = FriendService.current?.book.value;
    final friend = book?.friend(id);
    if (friend == null || friend.sharesWithMe.hidesRoster) {
      return const NothingUnderDuties();
    }
    final theirs = book!.rosterOf(id);
    final (:from, :to) = WidgetDuty.reach(roster, _today);
    final days = [
      for (var day = from; !day.isAfter(to); day = DutyRoster.dayAfter(day))
        day,
    ];
    return FriendUnderDuties(
      name: friend.name,
      types: {for (final day in days) day: ?theirs.typeOn(day)},
      sharedOff: theirs.offWith(roster, days),
    );
  }

  DateTime get _today => AppUtils.calendarDay(_readNow());

  /// The same as in the calendar of the duties, though never more than one's
  /// own: everybody's events would bury the duties.
  Future<WidgetUnderDuties> _entries(DutyRoster roster, LocalBox box) async {
    final (:from, :to) = WidgetDuty.reach(roster, _today);
    final phone = await _readPhone(from, to);
    final (:events, :jobs) = _bookmarks;
    final calendar = _find<CalendarViewController>();
    final entries = CustomCalendarController.entriesBetween(
      from,
      to,
      loaded: calendar == null
          ? null
          : CalendarMonthData(events: events, jobs: jobs, deviceEvents: phone),
      look: _find<DutySpaceController>()?.lookAt(phone) ?? const PhoneLook(),
      // Not what another widget had it opened for.
      layers: calendar?.ownLayers,
    );
    final own = <CalendarEntry>[];
    final bookmarked = <CalendarEntry>[];
    for (final entry in entries) {
      final isBookmark = entry.event != null || entry.job != null;
      (isBookmark ? bookmarked : own).add(entry);
    }
    return EntriesUnderDuties.of(
      [
        ...CalendarChip.forEntries(own),
        ..._lasting(CalendarChip.forEntries(bookmarked), box),
      ],
      from: from,
      to: to,
    );
  }

  /// Without a connection the app starts knowing no bookmarks: those of last
  /// time stay up.
  List<CalendarChip> _lasting(List<CalendarChip> chips, LocalBox box) {
    final uid = _currentUid();
    if (uid == null) return const [];
    if (_schedule.value == null) {
      return switch (box.read<Object?>(_bookmarksKey)) {
        {'owner': final String owner, 'chips': final List<Object?> kept}
            when owner == uid =>
          [for (final value in kept) ?_chipOf(value)],
        _ => chips,
      };
    }
    unawaited(
      box
          .write(_bookmarksKey, {
            'owner': uid,
            'chips': [for (final chip in chips) _valueOf(chip)],
          })
          .catchError((_) {}),
    );
    return chips;
  }

  static Map<String, Object?> _valueOf(CalendarChip chip) => {
    'type': chip.type.name,
    'label': chip.label,
    'first': AppUtils.formatIsoDate(chip.firstDay),
    'last': AppUtils.formatIsoDate(chip.lastDay),
    'time': chip.time.millisecondsSinceEpoch,
    'count': chip.count,
  };

  static CalendarChip? _chipOf(Object? value) => switch (value) {
    {
      'type': final String type,
      'label': final String label,
      'first': final String first,
      'last': final String last,
      'time': final int time,
      'count': final int count,
    } =>
      CalendarChip(
        type: .values.asNameMap()[type] ?? .eventDays,
        label: label,
        firstDay: DateTime.parse('${first}T00:00:00Z'),
        lastDay: DateTime.parse('${last}T00:00:00Z'),
        time: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
        count: count,
      ),
    _ => null,
  };

  /// All that are not over, and of the others those the calendar had on the
  /// screen.
  ({List<Event> events, List<JobPosting> jobs}) get _bookmarks {
    final events = <int, Event>{};
    final jobs = <int, JobPosting>{};
    for (final item
        in _schedule.value?.bookmarks ?? const <WidgetScheduleItem>[]) {
      if (item.event case final event?) events[item.id] = event;
      if (item.job case final job?) jobs[item.id] = job;
    }
    final now = _readNow().seoulInstant;
    bool isOver(WidgetScheduleItem item) =>
        item.dates.isNotEmpty && item.next(now) == null;
    if (_find<CalendarViewController>()?.bookmarksSeen case final seen?) {
      for (final event in seen.events) {
        if (isOver(.fromEvent(event))) {
          events.putIfAbsent(event.id, () => event);
        }
      }
      for (final job in seen.jobs) {
        if (isOver(.fromJob(job))) jobs.putIfAbsent(job.id, () => job);
      }
    }
    // A list of bookmarks does not always say of each that it is one.
    return (
      events: [
        for (final event in events.values) event.copyWith(isBookmarked: true),
      ],
      jobs: [for (final job in jobs.values) job.copyWith(isBookmarked: true)],
    );
  }

  Future<List<dcp.Event>> _readPhone(DateTime from, DateTime to) async {
    final had = _phone;
    if (had != null && !from.isBefore(had.from) && !to.isAfter(had.to)) {
      return had.events;
    }
    // The phone's calendar goes by the days of the phone.
    DateTime local(DateTime day) => DateTime(day.year, day.month, day.day);
    final events = await _find<CalendarViewController>()?.readDeviceEvents(
      local(from),
      local(DutyRoster.dayAfter(to)),
    );
    _phone = events == null ? null : (from: from, to: to, events: events);
    return events ?? const [];
  }
}
