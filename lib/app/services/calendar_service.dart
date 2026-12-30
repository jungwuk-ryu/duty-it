import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:synchronized/synchronized.dart';

class CalendarSaveResult {
  final String eventId;
  final bool created;

  const CalendarSaveResult(this.eventId, {required this.created});
}

/// Whether the app may use the phone's calendars.
enum CalendarAccess {
  allowed,

  /// The system can still ask.
  unasked,

  /// Only the settings can change it.
  refused,
}

extension CalendarPlace on Calendar {
  /// Whether it is on this device alone, and in nobody's account.
  bool get isOnlyHere =>
      accountName?.trim().toLowerCase() == 'local' ||
      accountType?.toLowerCase() == 'local';
}

class CalendarService extends GetxService {
  static const String registeredEventsBoxName =
      'calendarServiceRegisteredEvents';
  final LocalBox? _registrations;
  late final LocalBox _box =
      _registrations ?? LocalBox(registeredEventsBoxName);
  final DeviceCalendar _plugin;
  static const _channel = MethodChannel('com.dutyit.app/calendars');
  // The registration box is shared even if a sign-in replaces the service.
  static final Lock _saveLock = Lock();
  final RxInt revision = 0.obs;

  CalendarService({DeviceCalendar? plugin, this._registrations})
    : _plugin = plugin ?? DeviceCalendar.instance;

  Future<bool> checkPermission() async {
    if (kIsWeb) return false;
    return await _plugin.hasPermissions() == CalendarPermissionStatus.granted;
  }

  Future<CalendarAccess> access() async {
    if (kIsWeb) return CalendarAccess.refused;
    return switch (await _plugin.hasPermissions()) {
      CalendarPermissionStatus.granted => CalendarAccess.allowed,
      CalendarPermissionStatus.notDetermined => CalendarAccess.unasked,
      // An Android says the same whether it was asked before or not.
      CalendarPermissionStatus.denied
          when defaultTargetPlatform == TargetPlatform.android =>
        CalendarAccess.unasked,
      _ => CalendarAccess.refused,
    };
  }

  /// Whether asking comes to nothing, so that only the settings can change it.
  /// An Android that was never asked says so too: there it only counts once a
  /// request was turned down.
  Future<bool> isRefusedForGood() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return await access() == CalendarAccess.refused;
    }
    return !await checkPermission() &&
        !await Permission.calendarFullAccess.shouldShowRequestRationale;
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    if (await checkPermission()) return true;
    return await _plugin.requestPermissions() ==
        CalendarPermissionStatus.granted;
  }

  /// All of them, those that can only be read too.
  Future<List<Calendar>> getCalendars() async {
    if (kIsWeb) return [];
    return _plugin.listCalendars();
  }

  /// The ids of those that are switched off in the phone's own calendar. Only
  /// an Android tells, and still hands out what is in them.
  Future<Set<String>> hiddenCalendars() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return {};
    return {
      for (final calendar in await _plugin.listCalendars())
        if (calendar.hidden) calendar.id,
    };
  }

  /// Those one can save something to. The one for duties holds nothing else.
  Future<List<Calendar>> getWritableCalendars() async {
    final calendars = (await _plugin.listCalendars())
        .where((calendar) => !calendar.readOnly && !calendar.hidden)
        .where((calendar) => calendar.name != DutyEntry.calendarName)
        .toList();
    calendars.sort((a, b) {
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return calendars;
  }

  Future<String> createLocalCalendar() =>
      _plugin.createCalendar(name: '듀잇', colorHex: '#C63C33');

  Future<String?> findRegisteredEventId(String id) =>
      _saveLock.synchronized(() => _findRegisteredEventId(id));

  Future<void> _requireRegistrations() async {
    if (!await _box.initStorage) {
      // We cannot tell whether this event is already on the device.
      throw StateError('Calendar registrations unavailable');
    }
  }

  Future<String?> _findRegisteredEventId(String id) async {
    await _requireRegistrations();
    final eventId = _registration(id, strict: true);
    if (eventId == null) return null;
    if (await _isStillSaved(eventId)) {
      await _savePendingRegistrations();
      return eventId;
    }
    // The user may have removed the saved event in their calendar app.
    await _box.remove(id);
    return null;
  }

  Future<CalendarSaveResult> addEvent({
    required String calendarId,
    required String title,
    required DateTime startDate,
    required DateTime endDate,
    required String id,
    String? description,
    bool isAllDay = false,
  }) => _saveLock.synchronized(() async {
    final existing = await _findRegisteredEventId(id);
    if (existing != null) return CalendarSaveResult(existing, created: false);

    final eventId = await _create(
      calendarId: calendarId,
      title: title,
      startDate: startDate,
      endDate: endDate,
      isAllDay: isAllDay,
      description: description,
    );
    // The device has already saved it. Keep the ID in memory even if the
    // metadata cannot be flushed, so a retry does not create a second copy.
    _box.writeInMemory(id, eventId);
    await _savePendingRegistrations();
    revision.value++;
    return CalendarSaveResult(eventId, created: true);
  });

  Future<String> _create({
    required String calendarId,
    required String title,
    required DateTime startDate,
    required DateTime endDate,
    required bool isAllDay,
    String? description,
  }) async {
    final eventId = await _plugin.createEvent(
      calendarId: calendarId,
      title: title,
      startDate: startDate,
      endDate: endDate,
      isAllDay: isAllDay,
      description: description,
      // A day is the same one wherever the phone is.
      timeZone: isAllDay ? null : 'Asia/Seoul',
      availability: EventAvailability.busy,
    );
    if (eventId.trim().isEmpty) {
      throw StateError('Calendar did not return an event ID');
    }
    return eventId;
  }

  /// Writes something of the person's own into [calendarId], which is theirs
  /// from then on, and has the phone remind of it [remindMinutes] before.
  /// Returns its ID, and whether the phone will.
  Future<({String eventId, bool isReminded})> write({
    required String calendarId,
    required String title,
    required DateTime startDate,
    required DateTime endDate,
    bool isAllDay = false,
    int? remindMinutes,
  }) async {
    final eventId = await _create(
      calendarId: calendarId,
      title: title,
      startDate: startDate,
      endDate: endDate,
      isAllDay: isAllDay,
    );
    final isReminded =
        remindMinutes != null && await _remind(eventId, remindMinutes);
    revision.value++;
    return (eventId: eventId, isReminded: isReminded);
  }

  /// Some calendars take no reminders.
  Future<bool> _remind(String eventId, int minutes) async {
    try {
      return await _channel.invokeMethod<bool>('remind', {
            'event': eventId,
            'minutes': minutes,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Whether this is a phone of Samsung's, with the calendar it has.
  Future<bool> isGalaxy() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _channel.invokeMethod<bool>('isGalaxy') ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  /// Opens the settings as near as we may to the accounts whose calendars the
  /// phone has.
  Future<void> openAccounts() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android &&
          (await _channel.invokeMethod<bool>('accounts') ?? false)) {
        return;
      }
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
    await openAppSettings();
  }

  /// Takes an event out of the phone's calendar again.
  Future<void> remove(String eventId) async {
    try {
      await _plugin.deleteEvent(eventId: eventId);
    } on DeviceCalendarException catch (error) {
      // Somebody was quicker.
      if (error.errorCode != DeviceCalendarError.notFound) rethrow;
    } finally {
      revision.value++;
    }
  }

  Future<void> _savePendingRegistrations() async {
    try {
      await _box.save();
    } catch (_) {
      // LocalBox logged the error and will retry on the next save. Report
      // the successful device save to the user even when out of space.
    }
  }

  /// Takes in events saved to the device calendar outside the app, as Siri
  /// saves them, so that the calendar here knows them as its own copies. A
  /// copy the app already knows stays the one it knows, unless the user has
  /// removed it from their calendar since.
  Future<void> adoptRegistrations(Map<String, String> registrations) =>
      _saveLock.synchronized(() async {
        await _requireRegistrations();
        final updates = <String, String>{};
        for (final MapEntry(key: id, value: eventId) in registrations.entries) {
          if (id.trim().isEmpty || eventId.trim().isEmpty) continue;
          final known = _registration(id, strict: true);
          if (known == eventId) continue;
          if (known != null && await _isStillSaved(known)) continue;
          updates[id] = eventId;
        }
        updates.forEach(_box.writeInMemory);
        if (updates.isNotEmpty) revision.value++;
        // A previous write may have reached memory alone. Siri may forget
        // its pending IDs only once the whole batch has reached storage.
        await _box.save();
      });

  /// Transient errors must leave both the app's ID and any pending Siri ID
  /// intact until the next sync can check again.
  Future<bool> _isStillSaved(String eventId) async {
    try {
      return await _plugin
              .getEvent(eventId)
              .timeout(const Duration(seconds: 5)) !=
          null;
    } on DeviceCalendarException catch (error) {
      if (error.errorCode == DeviceCalendarError.notFound) return false;
      rethrow;
    }
  }

  /// Shows an event in the device's calendar until it is closed there. Given
  /// a repeating event's instance ID, that is the one it shows.
  Future<void> showEventModal(String eventId) async {
    try {
      await _plugin.showEventModal(eventId);
    } finally {
      // It may have been changed or removed there, or be gone already.
      revision.value++;
    }
  }

  /// What somebody has in their calendars, without what was called off. The
  /// duties the app put there itself are not among it: the roster shows them
  /// already.
  Future<List<Event>> retrieveEvents(DateTime start, DateTime end) async {
    if (kIsWeb) return [];
    return [
      for (final event in await _plugin.listEvents(start, end))
        if (event.status != EventStatus.canceled &&
            !DutyEntry.wrote(event.description))
          event,
    ];
  }

  String? _registration(String id, {required bool strict}) {
    final value = _box.read<Object>(id);
    if (value == null) return null;
    if (value is String && value.trim().isNotEmpty) return value;
    // A different app version may understand this record. Don't overwrite
    // it, or let one bad registration prevent the month from rendering.
    if (strict) throw const FormatException('Unknown calendar registration');
    return null;
  }

  String? getRegisteredEventId(String id) => _registration(id, strict: false);

  bool isRegistered(String id) => getRegisteredEventId(id) != null;
}
