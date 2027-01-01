import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/plans/duty_clash.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';

/// ```
///  8  9 10 11 12 13 14 15 16 17 18
///  D  E  E  N  N  O  O  D  D  V  T
/// ```
const _ids = 'D D E E O O D D E E N N O O D D V T';

DateTime _at(String text) =>
    DateTime.parse('${text.replaceFirst(' ', 'T')}:00+09:00');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DutySpaceFixture duty;

  setUp(() async {
    duty = await DutySpaceFixture.open(ids: _ids);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
  });
  tearDown(closeDutySpace);

  CalendarEntry phone(int day, String hours, {bool isForeign = false}) =>
      CalendarEntry.forDeviceEvent(
        phoneEvent('치과', DateTime.utc(2026, 12, day), hours: hours),
        isForeign: isForeign,
      );

  CalendarEntry event(
    String start,
    String end, {
    bool isBookmarked = true,
    String type = 'CONFERENCE',
  }) => CalendarEntry.forEvent(
    Event(
      id: 7,
      title: '간호 학술대회',
      eventTypeCode: type,
      startAt: _at(start),
      endAt: _at(end),
      isBookmarked: isBookmarked,
    ),
  ).single;

  /// `N 12: 나이트 근무와 겹쳐요`, with a `z` where they do not work then.
  String? said(CalendarEntry entry) => switch (OwnDays.clashOf(entry)) {
    final clash? =>
      '${clash.isAtWork ? '' : 'z '}${clash.type.id} ${clash.day.day}: '
          '${clash.words}',
    null => null,
  };

  test('an appointment at work', () {
    expect(said(phone(15, '14:00-15:00')), 'D 15: 데이 근무와 겹쳐요');
    expect(said(phone(10, '19:00-20:00')), 'E 10: 이브닝 근무와 겹쳐요');
    // It begins in the night, or goes on into it until midnight.
    expect(said(phone(12, '06:00-06:30')), 'N 12: 전날 나이트 근무와 겹쳐요');
    expect(said(phone(11, '21:00-00:00')), 'N 11: 나이트 근무와 겹쳐요');
  });

  test('nothing for one that is out of the way', () {
    expect(said(phone(14, '14:00-15:00')), isNull);
    expect(said(phone(15, '17:00-18:00')), isNull);
    // A whole day says nothing of its hours.
    expect(
      said(
        CalendarEntry.forDeviceEvent(phoneEvent('생일', DateTime(2026, 12, 15))),
      ),
      isNull,
    );
    // Over by noon today.
    expect(said(phone(8, '09:00-10:00')), isNull);
  });

  test('nor for what is not theirs', () {
    expect(said(phone(15, '14:00-15:00', isForeign: true)), isNull);
  });

  test('the way to work counts once it is known', () {
    expect(said(phone(10, '13:30-14:30')), isNull);
    duty.store.saveTiming(
      commuteMinutes: 60,
      earlyMinutes: 0,
      prepareMinutes: 0,
    );
    expect(said(phone(10, '13:30-14:30')), 'E 10: 이브닝 출근 시간과 겹쳐요');
  });

  test('the sleep after a night is not work', () {
    expect(said(phone(13, '10:00-11:00')), 'z N 13: 나이트 마치고 자는 시간이에요');
  });

  test('an event counts once it is bookmarked', () {
    const start = '2026-12-15 10:00';
    const end = '2026-12-15 17:00';
    expect(said(event(start, end)), 'D 15: 데이 근무와 겹쳐요');
    expect(said(event(start, end, isBookmarked: false)), isNull);
    // So it does in the phone's calendar.
    duty.phoneCalendar.registered['7'] = 'copy';
    expect(said(event(start, end, isBookmarked: false)), 'D 15: 데이 근무와 겹쳐요');
    duty.phoneCalendar.registered.clear();
    // One does not go anywhere for this one.
    duty.store.saveTiming(
      commuteMinutes: 60,
      earlyMinutes: 0,
      prepareMinutes: 0,
    );
    final online = event(
      '2026-12-10 13:00',
      '2026-12-10 14:30',
      type: 'WEBINAR',
    );
    expect(said(online), isNull);
  });

  test('of several days the first with a duty is looked at', () {
    expect(
      said(event('2026-12-13 10:00', '2026-12-16 17:00')),
      'D 15: 4일 중 2일이 근무예요',
    );
    expect(said(event('2026-12-13 10:00', '2026-12-14 17:00')), isNull);
  });

  test('those kept in Duit count as well', () async {
    duty.phoneCalendar
      ..isAllowed = false
      ..asked = 1;
    await duty.plans.add(
      Plan(title: '부산', day: dutyDate('2026-12-14'), nights: 1),
    );
    final MapEntry(key: id, value: plan) = duty.plans.kept.value.entries.single;
    expect(said(CalendarEntry.forPlan(id, plan)), 'D 15: 이틀 중 하루가 근무예요');
  });

  test('nobody without duties hears of any', () {
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
    expect(said(phone(15, '14:00-15:00')), isNull);
  });

  group('one is told from another', () {
    String keyOf(CalendarEntry entry) => OwnDays.clashOf(entry)!.key;

    test('by what it is, its day and the duty', () {
      final before = keyOf(phone(15, '14:00-15:00'));
      expect(keyOf(phone(15, '14:00-15:00')), before);
      expect(keyOf(phone(16, '14:00-15:00')), isNot(before));
      duty.store.setDuties({dutyDate('2026-12-15'): 'E'});
      expect(OwnDays.clashOf(phone(15, '14:00-15:00')), isNull);
      expect(keyOf(phone(15, '14:30-16:00')), isNot(before));
    });

    test('while all of a class every week are one', () {
      CalendarEntry pilates(int day) => CalendarEntry.forDeviceEvent(
        phoneEvent(
          '필라테스',
          DateTime.utc(2026, 12, day),
          hours: '19:00-20:00',
          series: 'pilates',
        ),
      );
      expect(keyOf(pilates(9)), keyOf(pilates(10)));
    });

    test('and they are put together by title and duty', () {
      final groups = DutyClash.grouped([
        for (final entry in [
          phone(15, '14:00-15:00'),
          event('2026-12-15 10:00', '2026-12-15 17:00'),
          phone(10, '16:00-17:00'),
          phone(16, '09:00-10:00'),
        ])
          OwnDays.clashOf(entry)!,
      ]);
      expect(
        [
          for (final group in groups)
            '${group.first.entry.title} ${group.map((one) => one.day.day)}',
        ],
        ['치과 (10)', '간호 학술대회 (15)', '치과 (15, 16)'],
      );
    });
  });
}
