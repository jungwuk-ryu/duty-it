import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';

/// Something in the phone's calendar, in December 2026 unless it says
/// otherwise.
CalendarNote note(
  String title,
  int day, {
  int? to,
  int month = 12,
  int year = 2026,
  bool isLong = true,
  String calendar = '',
}) => CalendarNote(
  title: title,
  firstDay: DateTime.utc(year, month, day),
  lastDay: DateTime.utc(year, month, to ?? day),
  isLong: isLong,
  calendar: calendar,
);

/// A letter for each day of [month], a dot for none, each written by its
/// [names] if it has one.
List<CalendarNote> notesOf(
  DateTime month,
  String letters, [
  Map<String, String> names = const {},
  String calendar = '',
]) => [
  for (final (index, letter) in letters.split('').indexed)
    if (letter != '.')
      note(
        names[letter] ?? letter,
        index + 1,
        month: month.month,
        year: month.year,
        calendar: calendar,
      ),
];

/// An event in the phone's calendar, all day long unless it has [hours] such
/// as `07:00-15:00`. Those of one [series] are the same event again and again.
Event phoneEvent(
  String title,
  DateTime day, {
  DateTime? to,
  String? hours,
  String calendar = 'mine',
  EventStatus status = EventStatus.confirmed,
  EventAvailability availability = EventAvailability.busy,
  String? series,
}) {
  DateTime at(DateTime day, String time) {
    final [hour, minute] = time.split(':').map(int.parse).toList();
    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  final last = to ?? day;
  var start = DateTime(day.year, day.month, day.day);
  var end = DateTime(last.year, last.month, last.day + 1);
  if (hours?.split('-') case [final from, final until]) {
    start = at(day, from);
    end = at(last, until);
    // It runs into the next day.
    if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
  }
  return Event(
    eventId: series ?? '$calendar-$title-$day',
    instanceId: '$calendar-$title-$day',
    calendarId: calendar,
    title: title,
    startDate: start,
    endDate: end,
    isAllDay: hours == null,
    availability: availability,
    status: status,
    isRecurring: series != null,
  );
}

/// All-day events with a letter for each day of [month], a dot for none.
List<Event> phoneEventsOf(
  DateTime month,
  String letters, {
  Map<String, String> names = const {},
  String calendar = 'mine',
}) => [
  for (final (index, letter) in letters.split('').indexed)
    if (letter != '.')
      phoneEvent(
        names[letter] ?? letter,
        DateTime(month.year, month.month, index + 1),
        calendar: calendar,
      ),
];
