import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/friends/gathering.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/phone_look.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// A day I start to work on, and the group of friends who know of it.
typedef _FirstDay = ({DateTime day, int gathering, String? note});

/// One month of the calendar: what it marks, and which of its days is
/// selected.
class CustomCalendarController {
  CustomCalendarController(this.calendarMonth, {this._lookAt});

  final DateTime calendarMonth;

  /// Tells what the device's events are to whoever the month is shown to. The
  /// ones that are there in another form are left out.
  final PhoneLook Function(List<dcp.Event> events)? _lookAt;
  PhoneLook _look = const PhoneLook();

  late final CalendarViewController _calendar =
      Get.find<CalendarViewController>();
  AppSettingsService get _settings => Get.find<AppSettingsService>();

  /// What has loaded of the month, or null before anything has.
  final Rxn<CalendarMonthData> data = Rxn();

  /// The month's entries for the layers turned on.
  final RxList<CalendarEntry> entries = RxList();

  /// The [entries], and those of the layers turned off.
  List<CalendarEntry> get everyEntry {
    // They change along with those that are shown.
    final shown = entries.toList();
    if (CalendarLayer.values.every(_calendar.layers.contains)) return shown;
    return entriesBetween(
      _first,
      _last,
      loaded: data.value,
      look: _look,
      layers: const CalendarLayers(),
    );
  }

  late final _first = DateTime.utc(calendarMonth.year, calendarMonth.month);
  late final _last = DateTime.utc(
    calendarMonth.year,
    calendarMonth.month + 1,
    0,
  );

  /// The entries on each day of the month, in the order the agenda lists
  /// them.
  final Rx<Map<DateTime, List<CalendarEntry>>> byDay = Rx(const {});

  /// The marks the month draws for its entries.
  final RxList<CalendarChip> chips = RxList();

  /// The agenda sections opened in full on the selected day.
  final RxSet<String> expanded = RxSet();

  final _subscriptions = <StreamSubscription<Object?>>[];
  StreamSubscription<CalendarMonthData>? _loading;
  String? _loadedScope;

  /// Whether nothing can be shown yet: before the first answer, unless a
  /// cache has already filled the month.
  bool get isLoading {
    final loaded = data.value;
    return loaded == null ||
        (!loaded.settled && entries.every((e) => e.isKnown));
  }

  DateTime get selectedDay => _calendar.selectedDayIn(calendarMonth);

  bool isInMonth(DateTime day) => DateUtils.isSameMonth(day, calendarMonth);

  /// Selects [day], turning to its month when it is one of the days shown
  /// around this one.
  void selectDay(DateTime day, {bool animate = true}) {
    if (isInMonth(day)) {
      _calendar.selectDay(day);
    } else {
      _calendar.showDay(day, animate: animate);
    }
  }

  /// The entries on [day] of the month, in the order the agenda lists them.
  List<CalendarEntry> entriesOn(DateTime day) =>
      byDay.value[AppUtils.calendarDay(day)] ?? const [];

  /// The first day of the month after [day] on which something begins, for a
  /// day with nothing on it.
  DateTime? nextDayWithEntries(DateTime day) {
    final last = AppUtils.calendarDay(AppUtils.endOfMonth(calendarMonth));
    DateTime? next;
    for (final entry in entries) {
      final start = entry.startDay;
      if (!start.isAfter(day) || start.isAfter(last)) continue;
      if (next == null || start.isBefore(next)) next = start;
    }
    return next;
  }

  void retry() => _load();

  /// Follows a change in what the device's events are held against.
  void compareAgain() {
    final events = data.value?.deviceEvents ?? const [];
    if (events.isEmpty || _lookAt == null) return;
    if (_lookAt(events) != _look) _rebuild();
  }

  void init() {
    _load();
    final deviceCalendar = Get.find<CalendarService>();
    _subscriptions.addAll([
      _calendar.sessionChanges.listen((_) => _load()),
      deviceCalendar.revision.listen((_) => _load()),
      _settings.includeDeviceEvents.rxValue.listen((_) => _load()),
      _settings.hiddenDeviceCalendars.rxValue.listen((_) => _load()),
      _settings.shownDeviceCalendars.rxValue.listen((_) => _load()),
      _calendar.openedScopeChanges.listen((_) => _load()),
      for (final setting in [
        _settings.calendarBookmarkedOnly,
        _settings.rosterBookmarkedOnly,
      ])
        setting.rxValue.listen((_) => _load()),
      for (final setting in [_settings.calendarJobs, _settings.rosterJobs])
        setting.rxValue.listen((on) {
          if (on && data.value?.jobs == null) {
            _load();
          } else {
            _rebuild();
          }
        }),
      for (final setting in [
        _settings.calendarEventDays,
        _settings.calendarRecruitment,
        _settings.rosterEventDays,
        _settings.rosterRecruitment,
      ])
        setting.rxValue.listen((_) => _rebuild()),
      // A roster comes with choices of its own.
      if (DutyStore.current case final store?)
        store.settings.stream
            .map((settings) => settings.role == DutyRole.nurse)
            .distinct()
            .listen((_) => _load()),
      _calendar.selectedDayChanges.listen((_) => expanded.clear()),
      if (CandidacyBook.current case final book?) ...[
        book.candidacies.listen((_) => _rebuild()),
        book.postings.listen((_) => _rebuild()),
        book.examNumbers.listen((_) => _rebuild()),
      ],
      if (PlanBook.current case final book?)
        book.kept.listen((_) => _rebuild()),
      if (FriendService.current case final service?)
        service.book.stream
            .map(_firstDaysIn)
            .distinct(listEquals)
            .listen((_) => _rebuild()),
    ]);
  }

  void dispose() {
    _loading?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
  }

  /// Loads the month again. The previous account's or scope's events leave
  /// at once; a reload for the same, such as after a bookmark, keeps them up
  /// until the new ones arrive.
  void _load() {
    _loading?.cancel();
    final scope = _calendar.scope;
    if (scope != _loadedScope) {
      _loadedScope = scope;
      data.value = null;
      _rebuild();
    }
    _loading = _calendar.loadMonth(calendarMonth).listen((loaded) {
      data.value = loaded;
      _rebuild();
    });
  }

  static List<CalendarEntry> _applications() {
    final book = CandidacyBook.current;
    if (book == null) return const [];
    return [
      for (final MapEntry(key: id, value: candidacy)
          in book.candidacies.value.entries)
        ...CalendarEntry.forCandidacy(
          candidacy,
          name: book.nameOf(id),
          place: book.shortNameOf(id),
          deadline: book.deadlineOf(id),
          note: [
            if (book.examNumbers.value[id] case final number?) '수험번호 $number',
            ?book.titleOf(id),
          ].join(' · '),
        ),
    ];
  }

  /// When I start to work, as far as I told friends who do so too.
  static List<_FirstDay> _firstDaysIn(FriendBook book) {
    final days = <DateTime, ({int gathering, Set<int> friends})>{};
    for (final group in Gathering.among(book.groups)) {
      if (group.startOn case final day?) {
        (days[day] ??= (gathering: group.id, friends: {})).friends.addAll([
          for (final MapEntry(key: id, value: theirs)
              in group.startDates.entries)
            if (theirs == day) id,
        ]);
      }
    }
    return [
      for (final MapEntry(key: day, value: (:gathering, :friends))
          in days.entries)
        (
          day: day,
          gathering: gathering,
          note: Gathering.alongside([
            for (final id in friends) ?book.friend(id)?.name,
          ]),
        ),
    ];
  }

  /// What there is without loading a month, whichever it is in.
  static List<CalendarEntry> knownEntries() => [
    if (FriendService.current?.book.value case final friends?)
      for (final (:day, :gathering, :note) in _firstDaysIn(friends))
        CalendarEntry.forFirstDay(day, gathering: gathering, note: note),
    ..._applications(),
    if (PlanBook.current case final book?)
      for (final MapEntry(key: id, value: plan) in book.kept.value.entries)
        CalendarEntry.forPlan(id, plan),
  ];

  /// What there is without loading from [first] to [last], and what was
  /// [loaded] for them, as far as it is of the [layers], or of those shown.
  static List<CalendarEntry> entriesBetween(
    DateTime first,
    DateTime last, {
    CalendarMonthData? loaded,
    PhoneLook look = const PhoneLook(),
    CalendarLayers? layers,
  }) {
    final known = [
      for (final entry in knownEntries())
        if (!entry.startDay.isAfter(last) && !entry.endDay.isBefore(first))
          entry,
    ];
    // Whoever is getting ready to apply has that day marked as theirs.
    final deadlines = {
      for (final entry in known)
        if (entry.application case (:final posting, step: null, place: _))
          posting,
    };
    return [
      ...known,
      if (loaded != null)
        for (final entry in Get.find<CalendarViewController>().entriesFor(
          loaded,
          foreign: look.foreign,
          layers: layers,
        ))
          if (!look.repeated.contains(entry.deviceEventId) &&
              !(entry.type == CalendarEntryType.jobDeadline &&
                  deadlines.contains(entry.job?.id)))
            entry,
    ];
  }

  void _rebuild() {
    final loaded = data.value;
    _look =
        _lookAt?.call(loaded?.deviceEvents ?? const []) ?? const PhoneLook();
    final (first, last) = (_first, _last);
    final all = entriesBetween(first, last, loaded: loaded, look: _look);
    final days = <DateTime, List<CalendarEntry>>{};
    for (final entry in all) {
      var day = entry.startDay.isBefore(first) ? first : entry.startDay;
      final end = entry.endDay.isAfter(last) ? last : entry.endDay;
      while (!day.isAfter(end)) {
        days.putIfAbsent(day, () => []).add(entry);
        day = day.add(const Duration(days: 1));
      }
    }
    for (final entries in days.values) {
      entries.sort(CalendarEntry.compareInDay);
    }
    byDay.value = days;
    chips.value = CalendarChip.forEntries(all);
    entries.value = all;
  }
}
