import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:get/get.dart';

/// What somebody wrote in the calendars of their phone, as far as a duty shows
/// in it.
class PhoneNotes {
  const PhoneNotes();

  CalendarService get _calendars => Get.find<CalendarService>();

  /// Whether the phone lets us look, without asking for it.
  Future<bool> get isAllowed => _calendars.checkPermission();

  /// Asks for it where that is left to do.
  Future<bool> ask() => _calendars.requestPermission();

  /// Everything from three months before [month] to two months after it.
  Future<List<CalendarNote>> around(DateTime month) async {
    final events = await _calendars
        .retrieveEvents(
          DateTime(month.year, month.month - 3),
          DateTime(month.year, month.month + 3),
        )
        .timeout(_patience);
    return [
      for (final event in events)
        if (event.status != EventStatus.canceled) noteOf(event),
    ];
  }

  /// What the phone's calendars are called, by their ids.
  Future<Map<String, String>> names() async => {
    for (final calendar in await _calendars.getCalendars().timeout(_patience))
      calendar.id: calendar.name,
  };

  static const _patience = Duration(seconds: 15);

  /// The title and the days of [event], and nothing else of it.
  static CalendarNote noteOf(Event event) {
    final first = AppUtils.calendarDay(event.startDate);
    final length = event.endDate.difference(event.startDate);
    // A night runs into the next day, but is on the day it begins.
    final last = event.isAllDay || length > const Duration(days: 1)
        ? AppUtils.calendarDay(
            event.endDate.subtract(const Duration(minutes: 1)),
          )
        : first;
    return CalendarNote(
      id: event.instanceId,
      title: event.title,
      firstDay: first,
      lastDay: last.isBefore(first) ? first : last,
      calendar: event.calendarId,
      isLong: event.isAllDay || length >= const Duration(hours: 4),
    );
  }
}
