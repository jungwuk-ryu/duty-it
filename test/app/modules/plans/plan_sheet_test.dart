import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_time_sheet.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_week.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

const _december =
    'D D E O O N N O O D D E E O O D D N N O O E E D O O D D E O N';

void main() {
  late DutySpaceFixture duty;
  late BuildContext page;

  tearDown(closeDutySpace);

  Future<void> begin(
    WidgetTester tester, {
    bool isNurse = true,
    double textScale = 1,
  }) async {
    duty = await DutySpaceFixture.open(ids: isNurse ? _december : '');
    duty.store.saveSettings(
      DutySpaceSettings(role: isNurse ? DutyRole.nurse : DutyRole.student),
    );
    duty.phoneCalendar.names = {'mine': '개인'};
    duty.settings.includeDeviceEvents.value = true;
    await pumpDutyPage(tester, const SizedBox.expand(), textScale: textScale);
    page = tester.element(find.byType(SizedBox).first);
  }

  Future<void> add(WidgetTester tester, [String day = '2026-12-08']) async {
    unawaited(PlanSheet.add(page, dutyDate(day)));
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) =>
      tap(tester, find.widgetWithText(AppNormalButton, '넣기'));

  /// Lets the snack bar go, whose queue outlives a test.
  Future<void> waitOut(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Finder chip(String label) => find.widgetWithText(ChoiceTag, label);
  bool isOn(WidgetTester tester, String label) =>
      tester.widget<ChoiceTag>(chip(label)).isOn;
  bool canSave(WidgetTester tester) => tester
      .widget<AppNormalButton>(find.widgetWithText(AppNormalButton, '넣기'))
      .enabled;

  testWidgets('leaves the phone at rest while it waits for words', (
    tester,
  ) async {
    await begin(tester);
    EditableText.debugDeterministicCursor = false;
    await add(tester);
    expect(tester.testTextInput.isVisible, isTrue);
    var frames = 0;
    for (var i = 0; i < 125; i++) {
      if (tester.binding.hasScheduledFrame) frames++;
      await tester.pump(const Duration(milliseconds: 8));
    }
    // A cursor that fades in and out has the whole screen drawn in each.
    expect(frames, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('what is written', () {
    testWidgets('is read, and goes into the phone’s calendar', (tester) async {
      await begin(tester);
      await add(tester);
      expect(canSave(tester), isFalse);
      await write(tester, '26일 저녁 7시 동기 모임');
      expect(findText('12월 26일 (토)'), findsOneWidget);
      expect(find.text('저녁 7시'), findsOneWidget);
      expect(findText('오프'), findsOneWidget);
      expect(isOn(tester, '저녁 19:00'), isTrue);
      expect(
        tester.widget<DutyMonthGrid>(find.byType(DutyMonthGrid)).addition,
        (
          first: dutyDate('2026-12-26'),
          last: dutyDate('2026-12-26'),
          name: '동기 모임',
        ),
      );
      expect(findTextContaining('다른 캘린더 앱에서도 보여요'), findsOneWidget);

      await save(tester);
      expect(find.byType(PlanSheet), findsNothing);
      final event = duty.phoneCalendar.written.single;
      expect(event.title, '동기 모임');
      expect(event.calendarId, 'mine');
      expect(
        event.startDate.isAtSameMomentAs(
          dutyTime('2026-12-26 19:00').seoulInstant,
        ),
        isTrue,
      );
      expect(duty.phoneCalendar.reminders, {'동기 모임': 60});
      expect(duty.plans.kept.value, isEmpty);
      expect(duty.calendar.selectedDay, dutyDate('2026-12-26'));
      expect(findTextContaining('에 넣었어요'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(duty.phoneCalendar.written, isEmpty);
      expect(findText('다시 뺐어요'), findsOneWidget);
      await waitOut(tester);
    });

    testWidgets('needs to say what it is', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '24일 저녁 7시');
      expect(canSave(tester), isFalse);
      expect(findText('무슨 일정인지도 적어 주세요'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(PlanSheet), findsOneWidget);
      expect(duty.phoneCalendar.written, isEmpty);
    });

    testWidgets('goes in from the keyboard, too', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '26일 저녁 7시 동기 모임');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(PlanSheet), findsNothing);
      expect(duty.phoneCalendar.written, hasLength(1));
      await waitOut(tester);
    });

    testWidgets('waits for a look where it meets a duty', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '23일 저녁 7시 저녁 약속');
      expect(findTextContaining('이브닝 근무와 겹침'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(PlanSheet), findsOneWidget);
      expect(duty.phoneCalendar.written, isEmpty);

      await save(tester);
      expect(duty.phoneCalendar.written, hasLength(1));
      await waitOut(tester);
    });

    testWidgets('may come from an example', (tester) async {
      await begin(tester);
      await add(tester);
      await tap(tester, chip('14일 저녁 7시 동기 모임'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '14일 저녁 7시 동기 모임',
      );
      expect(findText('12월 14일 (월)'), findsOneWidget);
      expect(chip('내일 2시 영화'), findsNothing);
      expect(canSave(tester), isTrue);
    });

    testWidgets('happens once, and says so where it said more', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '매주 화요일 7시 필라테스');
      expect(findTextContaining('한 번만 추가'), findsOneWidget);
    });
  });

  group('choices', () {
    testWidgets('of an hour that was meant for the morning', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '26일 7시 등산');
      expect(isOn(tester, '저녁 19:00'), isTrue);
      await tap(tester, chip('아니면 07:00'));
      expect(find.text('오전 7시'), findsOneWidget);
      expect(isOn(tester, '07:00'), isTrue);
      expect(find.textContaining('아니면'), findsNothing);
      await tap(tester, chip('종일'));
      expect(find.text('하루 종일'), findsOneWidget);
    });

    testWidgets('of an hour nobody offered', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '26일 동창회');
      await tap(tester, chip('다른 시각'));
      final fields = find.descendant(
        of: find.byType(PlanTimeSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), '2230');
      await tester.enterText(fields.at(1), '0100');
      await tester.pumpAndSettle();
      expect(findText('다음 날 01:00 종료'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppNormalButton, '이 시각으로'));
      await tester.pumpAndSettle();
      expect(isOn(tester, '22:30'), isTrue);
      await save(tester);
      final event = duty.phoneCalendar.written.single;
      expect(
        event.endDate.difference(event.startDate),
        const Duration(hours: 2, minutes: 30),
      );
      await waitOut(tester);
    });

    testWidgets('of the day, on the week and further away', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '동창회');
      await tester.tapAt(
        tester.getTopRight(find.byType(DutyMonthGrid)) + const Offset(-20, 10),
      );
      await tester.pumpAndSettle();
      expect(findText('12월 12일 (토)'), findsOneWidget);

      await tap(tester, find.text('다른 날'));
      expect(find.byType(DayPickSheet), findsOneWidget);
      expect(findText('점은 쉬는 날'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(DayPickSheet),
          matching: find.text('25'),
        ),
      );
      await tester.pumpAndSettle();
      expect(findText('12월 25일 (금)'), findsOneWidget);
      expect(tester.widget<PlanWeek>(find.byType(PlanWeek)).plan.title, '동창회');
    });

    testWidgets('of how long it goes on', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '25일 부산');
      await tap(tester, find.byIcon(Icons.add_rounded));
      expect(findText('12월 25일 (금) – 26일 (토)'), findsOneWidget);
      expect(findText('이틀 모두 쉬는 날'), findsOneWidget);
      await save(tester);
      final event = duty.phoneCalendar.written.single;
      expect(event.isAllDay, isTrue);
      expect(event.startDate, DateTime(2026, 12, 25));
      expect(event.endDate, DateTime(2026, 12, 27));
      expect(duty.phoneCalendar.reminders, isEmpty);
      await waitOut(tester);
    });

    testWidgets('of the calendar and the reminder, which are kept', (
      tester,
    ) async {
      await begin(tester);
      duty.phoneCalendar.names = {'mine': '개인', 'home': '가족'};
      await add(tester);
      await write(tester, '26일 저녁 7시 외식');
      expect(isOn(tester, '개인'), isTrue);
      await tap(tester, chip('가족'));
      await tap(tester, chip('전날 저녁 8시'));
      await save(tester);
      expect(duty.phoneCalendar.written.single.calendarId, 'home');
      expect(duty.phoneCalendar.reminders, {'외식': 23 * 60});
      await waitOut(tester);

      await add(tester);
      await write(tester, '26일 저녁 7시 영화');
      expect(isOn(tester, '가족'), isTrue);
      expect(isOn(tester, '전날 저녁 8시'), isTrue);
    });

    testWidgets('scroll to the one the words chose', (tester) async {
      await begin(tester);
      await add(tester);
      await write(tester, '10일 저녁 7시 회식');
      final row = tester.getRect(find.byType(PlanSheet));
      final chosen = tester.getRect(chip('저녁 19:00'));
      expect(chosen.left, greaterThanOrEqualTo(row.left));
      expect(chosen.right, lessThanOrEqualTo(row.right));
    });
  });

  group('without the phone’s calendar', () {
    testWidgets('somebody is asked once, and it goes there', (tester) async {
      await begin(tester);
      duty.phoneCalendar.isAllowed = false;
      await add(tester);
      expect(findTextContaining('듀잇에만 저장돼요'), findsOneWidget);
      expect(duty.phoneCalendar.asked, 0);
      await write(tester, '26일 저녁 7시 동기 모임');
      await save(tester);
      expect(duty.phoneCalendar.asked, 1);
      expect(duty.phoneCalendar.written, hasLength(1));
      await waitOut(tester);
    });

    testWidgets('it stays in Duit after a no', (tester) async {
      await begin(tester);
      duty.phoneCalendar
        ..isAllowed = false
        ..willAllow = false;
      await add(tester);
      await write(tester, '26일 저녁 7시 동기 모임');
      await save(tester);
      expect(duty.phoneCalendar.written, isEmpty);
      expect(duty.plans.kept.value.values.single.title, '동기 모임');
      expect(findTextContaining('듀잇에만 있음'), findsOneWidget);
      await waitOut(tester);

      await add(tester);
      expect(findTextContaining('앱을 지우면 함께 사라져요'), findsOneWidget);
      expect(find.text('알림'), findsNothing);
    });

    testWidgets('one is made where the phone has none', (tester) async {
      await begin(tester);
      duty.phoneCalendar.names = {};
      await add(tester);
      await write(tester, '26일 저녁 7시 동기 모임');
      expect(findTextContaining('‘듀잇’ 캘린더를 만들어'), findsOneWidget);
      await save(tester);
      expect(duty.phoneCalendar.written.single.calendarId, 'made');
      await waitOut(tester);
    });
  });

  group('one kept in Duit', () {
    final dentist = Plan(
      title: '치과',
      day: dutyDate('2026-12-24'),
      start: 15 * 60,
    );

    Future<void> edit(WidgetTester tester, {bool isAllowed = false}) async {
      await begin(tester);
      duty.phoneCalendar
        ..isAllowed = isAllowed
        ..asked = 1;
      await duty.plans.change('one', dentist);
      unawaited(PlanSheet.edit(page, 'one'));
      await tester.pumpAndSettle();
    }

    testWidgets('is changed', (tester) async {
      await edit(tester);
      expect(find.text('일정 고치기'), findsOneWidget);
      expect(find.text('오후 3시'), findsOneWidget);
      // The others are weighed against, not itself.
      expect(findTextContaining('‘치과’'), findsNothing);
      await tap(tester, chip('저녁 19:00'));
      await tap(tester, find.text('고치기'));
      expect(duty.plans.kept.value['one']!.start, 19 * 60);
      expect(findText('일정을 고쳤어요'), findsOneWidget);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(duty.plans.kept.value['one'], dentist);
      expect(findText('고치기 전으로 돌렸어요'), findsOneWidget);
      await waitOut(tester);
    });

    testWidgets('is deleted, and comes back', (tester) async {
      await edit(tester);
      await tap(tester, find.text('지우기'));
      expect(duty.plans.kept.value, isEmpty);
      expect(findText('일정을 지웠어요'), findsOneWidget);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(duty.plans.kept.value, {'one': dentist});
      await waitOut(tester);
    });

    testWidgets('moves into the phone’s calendar once that is allowed', (
      tester,
    ) async {
      await edit(tester, isAllowed: true);
      expect(isOn(tester, '듀잇에만'), isTrue);
      expect(find.text('알림'), findsNothing);
      await tap(tester, chip('개인'));
      expect(find.text('알림'), findsOneWidget);
      await tap(tester, find.text('고치기'));
      expect(duty.plans.kept.value, isEmpty);
      expect(duty.phoneCalendar.written.single.title, '치과');
      await waitOut(tester);
    });
  });

  testWidgets('a student sees the other appointments, not duties', (
    tester,
  ) async {
    await begin(tester, isNurse: false);
    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        phoneEvent('토익 스터디', DateTime.utc(2026, 12, 26), hours: '13:00-15:00'),
        phoneEvent('엄마 생신', DateTime(2026, 12, 26)),
      ],
    );
    await add(tester);
    await write(tester, '26일 2시 병원 견학');
    expect(findTextContaining('‘토익 스터디’'), findsOneWidget);
    expect(find.textContaining('근무'), findsNothing);
    expect(tester.widget<PlanWeek>(find.byType(PlanWeek)).roster, isNull);
  });

  testWidgets('hours of the phone are told by Korea’s clock', (tester) async {
    await begin(tester, isNurse: false);
    // In UTC, as a phone elsewhere has it.
    dcp.Event at(String title, String from, String to) => dcp.Event(
      eventId: title,
      instanceId: title,
      calendarId: 'mine',
      title: title,
      startDate: dutyTime(from).seoulInstant,
      endDate: dutyTime(to).seoulInstant,
      isAllDay: false,
      availability: dcp.EventAvailability.busy,
      status: dcp.EventStatus.confirmed,
      isRecurring: false,
    );
    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        at('면접', '2026-12-26 15:00', '2026-12-26 16:00'),
        // The day before, as that phone has it.
        at('새벽 배송', '2026-12-27 07:00', '2026-12-27 08:00'),
      ],
    );
    await add(tester);
    await write(tester, '26일 15:30 영화');
    expect(findTextContaining('같은 시간에 ‘면접’'), findsOneWidget);
    await write(tester, '26일 18:30 영화');
    expect(findTextContaining('같은 시간에'), findsNothing);
    await write(tester, '27일 07:30 조조 영화');
    expect(findTextContaining('같은 시간에 ‘새벽 배송’'), findsOneWidget);
  });

  testWidgets('closed too early, it still says where it went', (tester) async {
    await begin(tester);
    final slow = Completer<void>();
    duty.phoneCalendar.holdsBack = slow;
    await add(tester);
    await write(tester, '26일 저녁 7시 동기 모임');
    await tester.tap(find.widgetWithText(AppNormalButton, '넣기'));
    // It turns until the phone has answered.
    await tester.pump(const Duration(milliseconds: 100));
    Navigator.of(page).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PlanSheet), findsNothing);
    slow.complete();
    await tester.pumpAndSettle();
    expect(duty.phoneCalendar.written, hasLength(1));
    expect(findTextContaining('에 넣었어요'), findsOneWidget);
    await waitOut(tester);
  });

  testWidgets('large text fits', (tester) async {
    await begin(tester, textScale: 2);
    await add(tester);
    await write(tester, '23일 저녁 7시 저녁 약속');
    expect(tester.takeException(), isNull);
  });
}
