import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/phone_notes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_space.dart';

void main() {
  final day = DateTime(2026, 12, 4);

  List<int> daysOf(Event event) {
    final note = PhoneNotes.noteOf(event);
    return [note.firstDay.day, note.lastDay.day];
  }

  test('a duty is on the day it begins', () {
    expect(daysOf(phoneEvent('D', day)), [4, 4]);
    expect(daysOf(phoneEvent('D', day, hours: '07:00-15:00')), [4, 4]);
    expect(daysOf(phoneEvent('N', day, hours: '23:00-07:30')), [4, 4]);
    expect(daysOf(phoneEvent('E', day, hours: '15:00-00:00')), [4, 4]);
  });

  test('one over several days is on all of them', () {
    final last = DateTime(2026, 12, 6);
    expect(daysOf(phoneEvent('휴가', day, to: last)), [4, 6]);
    expect(daysOf(phoneEvent('휴가', day, to: last, hours: '09:00-18:00')), [
      4,
      6,
    ]);
  });

  test('days are Korean calendar days without a time', () {
    final note = PhoneNotes.noteOf(phoneEvent('D', day));
    expect(note.firstDay, DateTime.utc(2026, 12, 4));
    expect(note.calendar, 'mine');
  });

  test('something short is told from a shift', () {
    bool isLong(String? hours) =>
        PhoneNotes.noteOf(phoneEvent('', day, hours: hours)).isLong;
    expect(isLong(null), isTrue);
    expect(isLong('07:00-15:00'), isTrue);
    expect(isLong('19:00-20:30'), isFalse);
  });

  test('looks from three months ago to two months ahead', () async {
    final phone = Get.put<CalendarService>(FakePhoneCalendar());
    addTearDown(Get.reset);
    (phone as FakePhoneCalendar)
      ..events = [
        phoneEvent('D', day),
        phoneEvent('E', day, status: EventStatus.canceled),
      ]
      ..names = {'mine': '개인'};
    final notes = await const PhoneNotes().around(DateTime.utc(2026, 12));
    expect(notes.map((note) => note.title), ['D']);
    expect(phone.looked, (DateTime(2026, 9), DateTime(2027, 3)));
    expect(await const PhoneNotes().names(), {'mine': '개인'});
  });
}
