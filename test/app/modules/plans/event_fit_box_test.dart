import 'package:device_calendar_plus/device_calendar_plus.dart'
    show EventStatus;
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

DateTime _at(String text) =>
    DateTime.parse('${text.replaceFirst(' ', 'T')}:00+09:00');

Event _event(String start, String end, {String title = '간호 학술대회'}) => Event(
  id: 7,
  title: title,
  eventTypeCode: 'CONFERENCE',
  startAt: _at(start),
  endAt: _at(end),
);

/// ```
///  8  9 10 11 12 13 14 15 16 17 18
///  D  E  E  N  N  O  O  D  D  V  T
/// ```
const _ids = 'D D E E O O D D E E N N O O D D V T';

void main() {
  late DutySpaceFixture duty;

  tearDown(closeDutySpace);

  Future<void> open(DutyRole role, {String ids = _ids}) async {
    duty = await DutySpaceFixture.open(ids: ids);
    duty.store.saveSettings(DutySpaceSettings(role: role));
  }

  Future<void> show(WidgetTester tester, Event event) =>
      pumpDutyPage(tester, EventFitBox(event));

  Finder days() => find.byType(StripDuty);

  testWidgets('a day off is told among the duties around it', (tester) async {
    await open(DutyRole.nurse);
    await show(tester, _event('2026-12-14 10:00', '2026-12-14 17:00'));
    expect(findText('오프라 갈 수 있어요'), findsOneWidget);
    expect(days(), findsNWidgets(7));
    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        RegExp('11일 나이트, 12일 나이트, 13일 오프, 14일 오프, 15일 데이, 16일 데이, 17일 연차'),
      ),
      findsOneWidget,
    );
    semantics.dispose();

    // The day itself is a tap away.
    await tester.tap(findText('오프라 갈 수 있어요'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    expect(find.text('12월 14일 (월)'), findsOneWidget);
  });

  testWidgets('the phone’s appointments are looked at too', (tester) async {
    await open(DutyRole.nurse);
    duty.phoneCalendar.events = [
      phoneEvent('치과', DateTime.utc(2026, 12, 14), hours: '14:00-15:00'),
    ];
    await show(tester, _event('2026-12-14 10:00', '2026-12-14 17:00'));
    expect(findText('같은 시간에 ‘치과’가 있어요'), findsOneWidget);
    expect(findText('근무와는 겹치지 않아요'), findsOneWidget);

    // It is gone there, and the page follows.
    duty.phoneCalendar
      ..events = []
      ..revision.value += 1;
    await tester.pumpAndSettle();
    expect(findText('오프라 갈 수 있어요'), findsOneWidget);
  });

  testWidgets('but not at one that was called off', (tester) async {
    await open(DutyRole.nurse);
    duty.phoneCalendar.events = [
      phoneEvent(
        '치과',
        DateTime.utc(2026, 12, 14),
        hours: '14:00-15:00',
        status: EventStatus.canceled,
      ),
    ];
    await show(tester, _event('2026-12-14 10:00', '2026-12-14 17:00'));
    expect(findText('오프라 갈 수 있어요'), findsOneWidget);
    expect(findTextContaining('치과'), findsNothing);
  });

  testWidgets('its own copy in the phone’s calendar is not in its way', (
    tester,
  ) async {
    await open(DutyRole.nurse);
    duty.phoneCalendar
      ..events = [
        phoneEvent('간호 학술대회', DateTime.utc(2026, 12, 14), hours: '10:00-17:00'),
        phoneEvent('학회 가는 날', DateTime.utc(2026, 12, 14), hours: '10:00-17:00'),
      ]
      ..registered['7'] = duty.phoneCalendar.events.last.eventId;
    await show(tester, _event('2026-12-14 10:00', '2026-12-14 17:00'));
    expect(findText('오프라 갈 수 있어요'), findsOneWidget);
    expect(findTextContaining('있어요'), findsOneWidget);
  });

  testWidgets('a day without a roster can be wished for', (tester) async {
    await open(DutyRole.nurse);
    final first = dutyDate('2027-01-14');
    final second = dutyDate('2027-01-15');
    await show(tester, _event('2027-01-14 10:00', '2027-01-15 17:00'));
    expect(findText('1월 근무표가 아직 없어요'), findsOneWidget);
    expect(findText('근무표를 넣으면 갈 수 있는지 알려드려요'), findsOneWidget);
    // Nothing but dashes would tell nobody anything.
    expect(days(), findsNothing);

    await tester.tap(find.text('희망 오프로 표시'));
    await tester.pumpAndSettle();
    expect(duty.store.roster.value.wishes, {first, second});
    expect(findText('이틀 모두 희망 오프로 표시했어요'), findsOneWidget);
    expect(findText('오프가 되면 갈 수 있어요'), findsOneWidget);

    await tester.tap(find.text('표시 지우기'));
    await tester.pumpAndSettle();
    expect(duty.store.roster.value.wishes, isEmpty);
  });

  testWidgets('the last day to ask for days off is told while it is ahead', (
    tester,
  ) async {
    await open(DutyRole.nurse);
    final january = dutyDate('2027-01-01');
    duty.store.setWishDeadline(january, dutyDate('2026-12-20'));
    await show(tester, _event('2027-01-14 10:00', '2027-01-14 17:00'));
    expect(findText('희망 오프는 12월 20일까지 신청해요'), findsOneWidget);
    expect(find.text('희망 오프로 표시'), findsOneWidget);

    duty.store.setWishDeadline(january, dutyDate('2026-12-07'));
    await tester.pumpAndSettle();
    expect(findText('근무표를 넣으면 갈 수 있는지 알려드려요'), findsOneWidget);
    expect(find.text('희망 오프로 표시'), findsNothing);
  });

  testWidgets('a day left out of the roster is written from here', (
    tester,
  ) async {
    await open(DutyRole.nurse);
    await show(tester, _event('2026-12-21 10:00', '2026-12-21 17:00'));
    expect(findText('아직 근무를 적지 않은 날이에요'), findsOneWidget);
    expect(find.text('희망 오프로 표시'), findsNothing);
    await tester.tap(find.text('근무 적기'));
    await tester.pumpAndSettle();
    expect(find.text('12월 21일 (월)'), findsOneWidget);
  });

  testWidgets('somebody without duties hears of their appointments', (
    tester,
  ) async {
    await open(DutyRole.student, ids: '');
    await show(tester, _event('2026-12-14 10:00', '2026-12-14 17:00'));
    expect(findText('이날은 다른 일정이 없어요'), findsOneWidget);
    expect(days(), findsNothing);
    // There is no day of a roster to open.
    await tester.tap(findText('이날은 다른 일정이 없어요'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsNothing);
  });

  group('nothing is said', () {
    Future<void> expectNothing(WidgetTester tester, Event event) async {
      await show(tester, event);
      expect(find.byType(Text), findsNothing);
      expect(tester.getSize(find.byType(EventFitBox)).height, 0);
    }

    testWidgets('of a day nobody can know of', (tester) async {
      await open(DutyRole.student, ids: '');
      duty.phoneCalendar.isAllowed = false;
      await expectNothing(
        tester,
        _event('2026-12-14 10:00', '2026-12-14 17:00'),
      );
    });

    testWidgets('to a nurse who has not entered duties of any', (tester) async {
      await open(DutyRole.nurse, ids: '');
      duty.phoneCalendar.isAllowed = false;
      await expectNothing(
        tester,
        _event('2026-12-14 10:00', '2026-12-14 17:00'),
      );
    });

    testWidgets('of what is over, or has no date', (tester) async {
      await open(DutyRole.nurse);
      await expectNothing(
        tester,
        _event('2026-12-05 10:00', '2026-12-05 17:00'),
      );
      await tester.pumpWidget(const SizedBox());
      await expectNothing(tester, const Event(id: 7, title: '공모전'));
    });
  });

  test('a list is told of the duties alone', () async {
    await open(DutyRole.nurse);
    final event = _event('2026-12-14 10:00', '2026-12-14 17:00');
    duty.phoneCalendar.events = [
      phoneEvent('치과', DateTime.utc(2026, 12, 14), hours: '14:00-15:00'),
    ];
    expect(OwnDays.fitOf(event)?.kind, EventFitKind.free);
    expect(duty.phoneCalendar.checks, 0);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
    expect(OwnDays.fitOf(event), isNull);
  });

  test('duties written in the phone’s calendar are no appointments', () async {
    await open(DutyRole.nurse);
    duty.phoneCalendar.events = [
      phoneEvent('이브닝', DateTime(2026, 12, 9), to: DateTime(2026, 12, 10)),
      phoneEvent('나이트', DateTime(2026, 12, 11)),
      phoneEvent('나이트', DateTime(2026, 12, 12)),
      phoneEvent('은행', DateTime.utc(2026, 12, 12), hours: '15:00-15:30'),
    ];
    final others = await OwnDays.besides(
      _event('2026-12-12 10:00', '2026-12-12 12:00'),
      Plan(title: '', day: dutyDate('2026-12-12')),
    );
    expect(
      [for (final other in others(dutyDate('2026-12-12'))!) other.title],
      ['은행'],
    );
  });
}
