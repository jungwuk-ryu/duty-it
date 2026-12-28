import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

/// How the duties in the phone's calendar are doing.
enum DutyCalendarStatus {
  off,
  writing,
  written,

  /// The phone does not let us.
  refused,

  /// It did not work this time.
  failed,
}

/// What came of taking the duties out of the phone's calendar again.
enum DutyCalendarRemoval {
  /// The calendar is gone.
  removed,

  /// Somebody added something to it by hand. Only the duties are gone.
  keptOwnEntries,

  /// The phone does not let us any more, and it is all still there.
  notAllowed,
  failed,
}

/// Keeps a calendar in the phone that says what the roster says, so that the
/// duties show in whichever calendar app somebody uses. It is the app's own:
/// what people wrote themselves is in others, which stay as they are.
///
/// Nothing is remembered of what was written. Each time it looks at what is
/// there and changes what differs, so that it comes out right on a new phone,
/// after a run that was cut short, and where two phones share the calendar.
class DutyPhoneCalendar extends GetxService with WidgetsBindingObserver {
  DutyPhoneCalendar({
    required this._store,
    DeviceCalendar? plugin,
    this._now = DateTime.now,
    this._patience = const Duration(seconds: 1),
  }) : _plugin = plugin ?? DeviceCalendar.instance;

  final DutyStore _store;
  final DeviceCalendar _plugin;
  final DateTime Function() _now;

  /// How long to wait for the next change before writing one down.
  final Duration _patience;

  final status = DutyCalendarStatus.off.obs;

  /// How many days from this month on are in there, once that is known.
  final count = Rxn<int>();

  /// Whether the calendar was gone from the phone, and we stopped for that.
  final isMissing = false.obs;

  // One phone has one calendar, even while a sign-in replaces this service.
  static final _lock = Lock();
  static const _channel = MethodChannel('com.dutyit.app/calendars');

  final _workers = <Worker>[];
  Timer? _timer;

  bool get isOn => _store.phoneCalendarId.value != null;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _workers
      ..add(ever(_store.roster, (_) => _schedule()))
      ..add(ever(_store.entryStyle, (_) => _schedule()));
    if (isOn) {
      status.value = DutyCalendarStatus.written;
      _schedule();
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    for (final worker in _workers) {
      worker.dispose();
    }
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Somebody may have been in their calendar app, or in the settings.
    if (state == AppLifecycleState.resumed) _schedule();
  }

  void _schedule() {
    if (!isOn || isClosed) return;
    _timer?.cancel();
    _timer = Timer(_patience, () => unawaited(update()));
  }

  /// Makes the calendar, or takes up the one there is already, and fills it.
  /// Asks for leave where the phone has not given it. [status] tells what came
  /// of it, and [isOn] whether there is a calendar now.
  Future<void> connect() => _lock.synchronized(() async {
    if (isOn) return;
    status.value = DutyCalendarStatus.writing;
    try {
      if (await _plugin.requestPermissions() !=
          CalendarPermissionStatus.granted) {
        status.value = DutyCalendarStatus.refused;
        return;
      }
      final there = _named(await _plugin.listCalendars());
      _store.savePhoneCalendar(there?.id ?? await _make());
      isMissing.value = false;
    } catch (error, stack) {
      status.value = DutyCalendarStatus.failed;
      unawaited(reportError(error, stack));
      return;
    }
    await _update();
  });

  static Calendar? _named(List<Calendar> calendars) => calendars
      .where((it) => it.name == DutyEntry.calendarName && !it.readOnly)
      .firstOrNull;

  /// On an iPhone the phone itself is not always the right place: where iCloud
  /// keeps the calendars, one that is only on the phone stays out of sight.
  Future<String> _make() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final id = await _channel.invokeMethod<String>('create', {
        'name': DutyEntry.calendarName,
      });
      return id!;
    }
    return _plugin.createCalendar(
      name: DutyEntry.calendarName,
      colorHex: '#C63C33',
      platformOptions: const CreateCalendarOptionsAndroid(accountName: '듀잇'),
    );
  }

  /// Takes the calendar away again, and nothing else. Something added to it by
  /// hand is not ours to delete: then only the duties go.
  Future<DutyCalendarRemoval> disconnect() => _lock.synchronized(() async {
    final calendarId = _store.phoneCalendarId.value;
    if (calendarId == null) return DutyCalendarRemoval.removed;
    _timer?.cancel();
    try {
      final events = [
        // Phones look no further than some years at once.
        for (final years in const [-6, -3, 0, 3])
          ...await _plugin.listEvents(
            DateTime(_today.year + years, _today.month),
            DateTime(_today.year + years + 3, _today.month),
            calendarIds: [calendarId],
          ),
      ];
      final isOnlyOurs = events.every(_isOurs);
      if (isOnlyOurs) {
        await _unlessGone(() => _plugin.deleteCalendar(calendarId));
      } else {
        for (final id in {
          for (final event in events)
            if (_isOurs(event)) event.eventId,
        }) {
          await _unlessGone(() => _plugin.deleteEvent(eventId: id));
        }
      }
      _forget();
      return isOnlyOurs
          ? DutyCalendarRemoval.removed
          : DutyCalendarRemoval.keptOwnEntries;
    } catch (error, stack) {
      if (_isRefusal(error)) {
        _forget();
        return DutyCalendarRemoval.notAllowed;
      }
      unawaited(reportError(error, stack));
      return DutyCalendarRemoval.failed;
    }
  });

  void _forget() {
    _store.savePhoneCalendar(null);
    count.value = null;
    status.value = DutyCalendarStatus.off;
  }

  /// Brings the phone's calendar up to what the roster says.
  Future<void> update() => _lock.synchronized(_update);

  Future<void> _update() async {
    // A roster that could not be read this time is not an empty one.
    if (!isOn || isClosed || !_store.isReadable) return;
    try {
      if (await _plugin.hasPermissions() != CalendarPermissionStatus.granted) {
        status.value = DutyCalendarStatus.refused;
        return;
      }
      final calendarId = await _findCalendar();
      if (calendarId == null) return;
      count.value = await _write(calendarId);
      status.value = DutyCalendarStatus.written;
    } catch (error, stack) {
      if (_isRefusal(error)) {
        status.value = DutyCalendarStatus.refused;
        return;
      }
      status.value = DutyCalendarStatus.failed;
      unawaited(reportError(error, stack));
    }
  }

  static bool _isRefusal(Object error) =>
      error is DeviceCalendarException &&
      error.errorCode == DeviceCalendarError.permissionDenied;

  /// Our calendar, null where somebody took it away in their calendar app.
  /// Then we stop, instead of making it anew against their will.
  Future<String?> _findCalendar() async {
    final calendars = await _plugin.listCalendars();
    // Phones have at least one. Without any, something is wrong with them.
    if (calendars.isEmpty) throw StateError('No calendars');
    final id = _store.phoneCalendarId.value;
    if (calendars.any((calendar) => calendar.id == id)) return id;
    // It has another id on a new phone, and after signing in to iCloud again.
    final there = _named(calendars);
    if (there != null) {
      _store.savePhoneCalendar(there.id);
      return there.id;
    }
    _forget();
    isMissing.value = true;
    return null;
  }

  /// Returns how many days from this month on are in the calendar now.
  Future<int> _write(String calendarId) async {
    // On the first of a month last night still goes on.
    final yesterday = _today.subtract(const Duration(days: 1));
    final first = DateTime.utc(yesterday.year, yesterday.month);
    final end = DateTime.utc(first.year + 2, first.month);
    final events = await _plugin.listEvents(
      DateTime(first.year - 1, first.month),
      _local(end),
      calendarIds: [calendarId],
    );
    final own = <DateTime, List<Event>>{};
    for (final event in events) {
      if (_isOurs(event)) (own[_dayOf(event)] ??= []).add(event);
    }
    final roster = _store.roster.value;
    final style = _store.entryStyle.value;
    // Duties go in from this month on. What is there from before goes along.
    final days = {
      ...own.keys,
      for (final day in roster.days.keys)
        if (!day.isBefore(first) && day.isBefore(end)) day,
    }.toList()..sort();
    var written = 0;
    for (final day in days) {
      if (isClosed) break;
      final entry = DutyEntry.of(roster, day, style);
      await _putDay(calendarId, entry, own[day] ?? const []);
      if (entry != null && !day.isBefore(first)) written++;
    }
    return written;
  }

  /// Leaves [entry] on a day that has [there] now, and nothing else of ours.
  Future<void> _putDay(
    String calendarId,
    DutyEntry? entry,
    List<Event> there,
  ) async {
    // Two phones that share a calendar may both have written a duty. In this
    // order each of them keeps the same one of the two.
    final own = [...there]..sort((a, b) => _uid(a).compareTo(_uid(b)));
    final kept = entry == null
        ? null
        : own.where((event) => _says(event, entry)).firstOrNull ??
              own.where((event) => _canSay(event, entry)).firstOrNull;
    if (entry != null && (kept == null || !_says(kept, entry))) {
      status.value = DutyCalendarStatus.writing;
      await _put(calendarId, entry, over: kept);
    }
    for (final event in own) {
      if (event == kept) continue;
      status.value = DutyCalendarStatus.writing;
      await _unlessGone(() => _plugin.deleteEvent(eventId: event.eventId));
    }
  }

  /// Writes [entry] down, [over] another where there is one. That leaves alone
  /// what somebody added to it, such as an alert.
  Future<void> _put(
    String calendarId,
    DutyEntry entry, {
    required Event? over,
  }) async {
    final (start, end) = entry.isAllDay
        ? (_local(entry.start), _local(entry.end))
        : (_moment(entry.start), _moment(entry.end));
    final timeZone = entry.isAllDay ? null : 'Asia/Seoul';
    if (over != null) {
      // One that lasts all day stays on its day. An iPhone would take the end
      // it is given for one more day.
      return _plugin.updateEvent(
        eventId: over.eventId,
        title: entry.title,
        startDate: entry.isAllDay ? null : start,
        endDate: entry.isAllDay ? null : end,
        timeZone: timeZone,
      );
    }
    await _plugin.createEvent(
      calendarId: calendarId,
      title: entry.title,
      startDate: start,
      endDate: end,
      isAllDay: entry.isAllDay,
      description: DutyEntry.note,
      timeZone: timeZone,
      // A phone can keep quiet while an event goes on, though not all day.
      availability: entry.isAllDay
          ? EventAvailability.free
          : EventAvailability.busy,
    );
  }

  /// Does [action], unless what it is about is gone already.
  static Future<void> _unlessGone(Future<void> Function() action) async {
    try {
      await action();
    } on DeviceCalendarException catch (error) {
      if (error.errorCode != DeviceCalendarError.notFound) rethrow;
    }
  }

  static bool _isOurs(Event event) => DutyEntry.wrote(event.description);

  /// The part of an iPhone's id that is the same on all of somebody's devices.
  static String _uid(Event event) => event.eventId.split(':').last;

  static bool _says(Event event, DutyEntry entry) =>
      event.title == entry.title &&
      _canSay(event, entry) &&
      (entry.isAllDay ||
          event.startDate.isAtSameMomentAs(_moment(entry.start)) &&
              event.endDate.isAtSameMomentAs(_moment(entry.end)));

  /// Whether [event], which begins on the day of [entry], only needs other
  /// words or hours to say the same.
  static bool _canSay(Event event, DutyEntry entry) =>
      event.isAllDay == entry.isAllDay &&
      (!entry.isAllDay || AppUtils.isSameDay(event.endDate, entry.end));

  /// The day an event begins on, in Korea.
  static DateTime _dayOf(Event event) {
    final start = event.isAllDay
        ? event.startDate
        : event.startDate.toUtc().add(_ahead);
    return DateTime.utc(start.year, start.month, start.day);
  }

  static const _ahead = Duration(hours: 9);

  /// When it is [wall] o'clock in Korea.
  static DateTime _moment(DateTime wall) => wall.subtract(_ahead);

  /// The midnight [day] begins with on this phone.
  static DateTime _local(DateTime day) =>
      DateTime(day.year, day.month, day.day);

  DateTime get _today {
    final now = _now().toUtc().add(_ahead);
    return DateTime.utc(now.year, now.month, now.day);
  }
}
