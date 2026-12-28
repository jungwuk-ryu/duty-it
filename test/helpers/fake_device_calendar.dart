import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart';

class FakeDeviceCalendar implements DeviceCalendar {
  List<Calendar> calendars = [
    const Calendar(
      id: 'personal',
      name: '개인 캘린더',
      readOnly: false,
      isPrimary: true,
    ),
  ];
  final Map<String, Event> events = {};

  /// How often something in there was changed or taken away.
  int updateCalls = 0;
  int deleteCalls = 0;
  int createCalls = 0;
  int _lastId = 0;
  bool failCreation = false;
  CalendarPermissionStatus permission = CalendarPermissionStatus.granted;

  @override
  Future<CalendarPermissionStatus> hasPermissions() async => permission;

  @override
  Future<CalendarPermissionStatus> requestPermissions() async => permission;

  @override
  Future<List<Calendar>> listCalendars() async => calendars;

  @override
  Future<String> createCalendar({
    required String name,
    String? colorHex,
    CreateCalendarPlatformOptions? platformOptions,
  }) async {
    final id = 'calendar-${calendars.length}';
    calendars = [
      ...calendars,
      Calendar(id: id, name: name, colorHex: colorHex, readOnly: false),
    ];
    return id;
  }

  @override
  Future<void> deleteCalendar(String calendarId) async {
    calendars = [
      for (final calendar in calendars)
        if (calendar.id != calendarId) calendar,
    ];
    events.removeWhere((_, event) => event.calendarId == calendarId);
  }

  @override
  Future<List<Event>> listEvents(
    DateTime startDate,
    DateTime endDate, {
    List<String>? calendarIds,
  }) async {
    if (permission != CalendarPermissionStatus.granted) {
      throw const DeviceCalendarException(
        errorCode: DeviceCalendarError.permissionDenied,
        message: 'not allowed',
      );
    }
    // An iPhone lists no more than four years.
    assert(endDate.difference(startDate).inDays < 4 * 366);
    return [
      for (final event in events.values)
        if (calendarIds?.contains(event.calendarId) ?? true)
          if (event.startDate.isBefore(endDate) &&
              event.endDate.isAfter(startDate))
            event,
    ]..sort((a, b) => a.startDate.compareTo(b.startDate));
  }

  @override
  Future<void> updateEvent({
    required String eventId,
    String? title,
    DateTime? startDate,
    DateTime? endDate,
    String? description,
    String? location,
    bool? isAllDay,
    String? timeZone,
  }) async {
    updateCalls++;
    final before = events[eventId]!;
    if (isAllDay ?? before.isAllDay) {
      // As on an iPhone, where the end of such an event is its last day.
      endDate = endDate?.add(const Duration(days: 1));
    }
    events[eventId] = Event(
      eventId: eventId,
      instanceId: eventId,
      calendarId: before.calendarId,
      title: title ?? before.title,
      startDate: startDate ?? before.startDate,
      endDate: endDate ?? before.endDate,
      description: description ?? before.description,
      location: location ?? before.location,
      timeZone: timeZone ?? before.timeZone,
      isAllDay: isAllDay ?? before.isAllDay,
      availability: before.availability,
      status: before.status,
      isRecurring: false,
    );
  }

  @override
  Future<void> deleteEvent({required String eventId}) async {
    deleteCalls++;
    events.remove(eventId);
  }

  @override
  Future<Event?> getEvent(String id) async => events[id];

  @override
  Future<String> createEvent({
    required String calendarId,
    required String title,
    required DateTime startDate,
    required DateTime endDate,
    bool isAllDay = false,
    String? description,
    String? location,
    String? timeZone,
    EventAvailability availability = EventAvailability.busy,
  }) async {
    createCalls++;
    if (failCreation) throw StateError('write failed');
    final id = 'saved-${++_lastId}';
    events[id] = Event(
      eventId: id,
      instanceId: id,
      calendarId: calendarId,
      title: title,
      startDate: startDate,
      endDate: endDate,
      description: description,
      timeZone: timeZone,
      isAllDay: isAllDay,
      availability: availability,
      status: EventStatus.confirmed,
      isRecurring: false,
    );
    return id;
  }

  /// The events shown, by their IDs. Each stays up until [closeEvent].
  final shown = <String>[];
  Completer<void>? _open;
  void closeEvent() => _open?.complete();

  @override
  Future<void> showEventModal(String id) async {
    if (!events.containsKey(InstanceIdParser.parse(id).eventId)) {
      throw const DeviceCalendarException(
        errorCode: DeviceCalendarError.notFound,
        message: 'no such event',
      );
    }
    shown.add(id);
    await (_open = Completer<void>()).future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
