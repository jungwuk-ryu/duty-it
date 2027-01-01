import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_reminder.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/random_id.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// What was done with an appointment, and the way back.
class PlanChange {
  const PlanChange({
    required this.undo,
    this.isOnPhone = false,
    this.lacksReminder = false,
  });

  final Future<void> Function() undo;

  /// It is in the phone's calendar rather than in Duit alone.
  final bool isOnPhone;

  /// The reminder asked for could not be set.
  final bool lacksReminder;
}

/// Appointments of one's own. They go into the phone's calendar, where its
/// other apps have them too, or stay in Duit alone where that one may not be
/// used. The account never hears of them, and nobody else does.
class PlanBook extends GetxService with WidgetsBindingObserver {
  PlanBook({required this._box});

  static PlanBook? get current =>
      Get.isRegistered<PlanBook>() ? Get.find<PlanBook>() : null;

  final LocalBox _box;
  static const _key = 'local/plans';

  // A sign-in may replace it.
  CalendarService get _phone => Get.find<CalendarService>();

  /// Those in Duit alone, by their IDs.
  final kept = Rx<Map<String, Plan>>(const {});

  /// Whether the phone's calendar takes them, null until somebody looked.
  final access = Rxn<CalendarAccess>();

  /// The phone's calendars to choose from, the usual one first.
  final calendars = Rx<List<Calendar>>(const []);

  final _calendarId = RxnString();
  final _reminders = <String, PlanReminder>{};

  /// What went into the phone's calendar for several days, by its IDs there: one
  /// is away then, where others may only have marked what goes on.
  final outings = <String>{};

  /// The appointments whose clash with a duty somebody has taken note of, by
  /// what tells one from another.
  final seenClashes = Rx<Set<String>>(const {});

  /// More than anyone has ahead of them. The oldest go first.
  static const _mostNoted = 200;

  static Set<String> _latest(Iterable<String> ids) => ids.length > _mostNoted
      ? {...ids.skip(ids.length - _mostNoted)}
      : {...ids};

  /// Does not tell of [clashes] again.
  void seeClashes(Iterable<String> clashes) {
    seenClashes.value = _latest({...seenClashes.value, ...clashes});
    _save();
  }

  /// Somebody said no where the system would ask again. An Android does so
  /// once more, with nothing to tell the two apart.
  bool _isRefused = false;

  /// Where the next one goes, null where the phone has no calendar yet.
  Calendar? get calendar =>
      calendars.value.where((one) => one.id == _calendarId.value).firstOrNull ??
      calendars.value.firstOrNull;

  /// The reminder somebody chose last, for some hours and for whole days
  /// apart.
  PlanReminder reminderFor({required bool isAllDay}) =>
      _reminders[_kindOf(isAllDay)] ??
      (isAllDay ? PlanReminder.none : PlanReminder.hourBefore);

  static String _kindOf(bool isAllDay) => isAllDay ? 'days' : 'hours';

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    final saved = _box.read<Map<String, dynamic>>(_key) ?? const {};
    if (saved['kept'] case final Map<String, dynamic> plans) {
      kept.value = {
        for (final MapEntry(key: id, :value) in plans.entries)
          if (value is Map<String, dynamic>) id: ?Plan.fromValue(value),
      };
    }
    if (saved['calendar'] case final String id) _calendarId.value = id;
    if (saved['reminders'] case final Map<String, dynamic> reminders) {
      for (final MapEntry(key: kind, :value) in reminders.entries) {
        if (PlanReminder.fromName(value) case final reminder?) {
          _reminders[kind] = reminder;
        }
      }
    }
    _isRefused = saved['isRefused'] == true;
    outings.addAll(_textsOf(saved['outings']));
    seenClashes.value = {..._textsOf(saved['seenClashes'])};
  }

  static Iterable<String> _textsOf(Object? saved) =>
      saved is List ? saved.whereType<String>() : const [];

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The settings may say something else by now.
    if (state == AppLifecycleState.resumed && access.value != null) {
      unawaited(look());
    }
  }

  void _save() => unawaited(
    _box
        .write(_key, {
          'kept': {
            for (final MapEntry(key: id, value: plan) in kept.value.entries)
              id: plan.toValue(),
          },
          'calendar': ?_calendarId.value,
          'reminders': {
            for (final MapEntry(key: kind, value: reminder)
                in _reminders.entries)
              kind: reminder.name,
          },
          if (_isRefused) 'isRefused': true,
          if (outings.isNotEmpty) 'outings': [..._latest(outings)],
          if (seenClashes.value.isNotEmpty)
            'seenClashes': [...seenClashes.value],
        })
        .catchError((_) {}),
  );

  // Where they go ------------------------------------------------------------

  /// Finds out where an appointment would go.
  Future<void> look() async {
    var found = CalendarAccess.refused;
    var places = const <Calendar>[];
    try {
      found = await _phone.access().timeout(_patience);
      if (found == CalendarAccess.allowed) {
        places = await _phone.getWritableCalendars().timeout(_patience);
        if (_isRefused) {
          _isRefused = false;
          _save();
        }
      } else if (_isRefused) {
        found = CalendarAccess.refused;
      }
    } catch (error, stack) {
      // They stay in Duit until the phone answers.
      found = CalendarAccess.refused;
      unawaited(reportError(error, stack));
    }
    if (isClosed) return;
    calendars.value = places;
    access.value = found;
  }

  static const _patience = Duration(seconds: 5);

  Future<void> _ask() async {
    try {
      final allowed = await _phone.requestPermission();
      if (allowed == _isRefused) {
        _isRefused = !allowed;
        _save();
      }
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    await look();
  }

  /// Asks for the phone's calendar, or leads to where a no is taken back.
  Future<void> allow() async {
    final wasRefused = access.value == CalendarAccess.refused;
    await _ask();
    if (wasRefused && access.value == CalendarAccess.refused) {
      await openAppSettings();
    }
  }

  void pickCalendar(String id) {
    _calendarId.value = id;
    _save();
  }

  void pickReminder(PlanReminder reminder, {required bool isAllDay}) {
    _reminders[_kindOf(isAllDay)] = reminder;
    _save();
  }

  // What is done with them ---------------------------------------------------

  /// Puts [plan] into the phone's calendar, or keeps it here.
  Future<PlanChange> add(
    Plan plan, {
    PlanReminder reminder = PlanReminder.none,
  }) async {
    if (access.value == null) await look();
    if (access.value == CalendarAccess.unasked) await _ask();
    if (await _write(plan, reminder) case final change?) return change;
    final id = randomId(12);
    _keep(id, plan);
    return PlanChange(undo: () async => _keep(id, null));
  }

  /// Has [plan] take the place of the one kept as [id], in the phone's
  /// calendar where it is to go there.
  Future<PlanChange> change(
    String id,
    Plan plan, {
    bool toPhone = false,
    PlanReminder reminder = PlanReminder.none,
  }) async {
    final before = kept.value[id];
    final written = toPhone ? await _write(plan, reminder) : null;
    _keep(id, written == null ? plan : null);
    return PlanChange(
      isOnPhone: written != null,
      lacksReminder: written?.lacksReminder ?? false,
      undo: () async {
        await written?.undo();
        _keep(id, before);
      },
    );
  }

  PlanChange remove(String id) {
    final before = kept.value[id];
    _keep(id, null);
    return PlanChange(undo: () async => _keep(id, before));
  }

  /// Has [plan] in Duit as [id], or nothing with null.
  void _keep(String id, Plan? plan) {
    kept.value = {
      for (final MapEntry(:key, :value) in kept.value.entries)
        if (key != id) key: value,
      id: ?plan,
    };
    _save();
  }

  /// Null where the phone's calendar does not take it: it must not be lost
  /// then.
  Future<PlanChange?> _write(Plan plan, PlanReminder reminder) async {
    if (access.value != CalendarAccess.allowed) return null;
    final minutes = reminder.minutesBefore(plan);
    try {
      final calendarId = calendar?.id ?? await _phone.createLocalCalendar();
      final (:eventId, :isReminded) = await _phone.write(
        calendarId: calendarId,
        title: plan.title,
        startDate: plan.isAllDay ? _local(plan.day) : plan.from.seoulInstant,
        endDate: plan.isAllDay ? _local(plan.until) : plan.until.seoulInstant,
        isAllDay: plan.isAllDay,
        remindMinutes: minutes,
      );
      _show(calendarId);
      if (plan.nights > 0) {
        outings.add(eventId);
        _save();
      }
      return PlanChange(
        isOnPhone: true,
        lacksReminder: minutes != null && !isReminded,
        undo: () => _phone.remove(eventId),
      );
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      return null;
    }
  }

  /// A day of the phone's calendar begins with the phone's own midnight.
  static DateTime _local(DateTime day) =>
      DateTime(day.year, day.month, day.day);

  /// Whoever writes something down wants to see it.
  static void _show(String calendarId) {
    final AppSettingsService(:includeDeviceEvents, :hiddenDeviceCalendars) =
        Get.find<AppSettingsService>();
    if (!includeDeviceEvents.value) includeDeviceEvents.value = true;
    if (hiddenDeviceCalendars.value.contains(calendarId)) {
      hiddenDeviceCalendars.value = [
        for (final hidden in hiddenDeviceCalendars.value)
          if (hidden != calendarId) hidden,
      ];
    }
  }
}
