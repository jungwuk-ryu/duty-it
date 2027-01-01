import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_layers_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_link_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

Event _event(
  String title,
  int day, {
  String calendarId = 'home',
  int days = 1,
}) => Event(
  eventId: title,
  instanceId: title,
  calendarId: calendarId,
  title: title,
  startDate: DateTime(2026, 12, day),
  endDate: DateTime(2026, 12, day + days),
  isAllDay: true,
  availability: EventAvailability.free,
  status: EventStatus.confirmed,
  isRecurring: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  late DutySpaceFixture duty;

  /// Opens the sheet on a Tuesday, over the week of 6–12 December.
  Future<void> open(
    WidgetTester tester, {
    String ids = 'D D E E O N N N O O E D',
    void Function(DutySpaceFixture duty)? before,
    Future<void> Function(BuildContext context) show = CalendarLinkSheet.show,
  }) async {
    duty = await DutySpaceFixture.open(ids: ids);
    duty.phoneCalendar
      ..calendars = const [
        Calendar(
          id: 'family',
          name: '가족',
          readOnly: false,
          accountName: 'iCloud',
          accountType: 'CalDAV',
          colorHex: '#34C759',
        ),
        Calendar(
          id: 'home',
          name: '개인',
          readOnly: false,
          isPrimary: true,
          accountType: 'local',
          accountName: 'Default',
        ),
      ]
      ..events = [
        _event('엄마 생신', 9),
        _event('여행', 10, calendarId: 'family', days: 2),
        _event('치과', 22),
      ];
    before?.call(duty);
    late BuildContext page;
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
      size: const Size(390, 1800),
    );
    unawaited(show(page));
    await tester.pumpAndSettle();
  }

  Finder onStage(String text) => find.descendant(
    of: find.byType(CalendarLinkStage),
    matching: find.text(text),
  );

  /// Lets the snack bar go, and what waits to be written.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
  }

  testWidgets('duties go out to a calendar of their own, and back', (
    tester,
  ) async {
    await open(tester);
    expect(onStage('나이트'), findsNothing);
    expect(find.text('근무 이름'), findsNothing);

    await tester.tap(find.text('근무 내보내기'));
    await tester.pumpAndSettle();
    expect(duty.duties.isOn, isTrue);
    expect(findText('‘듀잇 근무’ 캘린더를 만들어 넣었어요'), findsOneWidget);
    expect(duty.phone.events, hasLength(12));
    // Sunday to Saturday: N N N O O E D.
    expect(onStage('나이트'), findsNWidgets(3));
    expect(onStage('오프'), findsNWidgets(2));
    expect(findTextContaining('12일치가 ‘듀잇 근무’ 캘린더에'), findsOneWidget);
    await settle(tester);

    await tester.tap(find.text('23–07'));
    await tester.pumpAndSettle();
    expect(duty.store.entryStyle.value.naming, DutyEntryName.hours);
    expect(onStage('23–07'), findsNWidgets(3));
    await tester.tap(find.text('쉬는 날도 넣기'));
    await tester.pumpAndSettle();
    expect(onStage('오프'), findsNothing);
    await tester.tap(find.text('시간에 맞춰 넣기'));
    await tester.pumpAndSettle();
    expect(onStage('23시'), findsNWidgets(3));
    expect(findText('출근부터 퇴근까지로 들어가요'), findsOneWidget);
    await settle(tester);
    expect(duty.phone.events, hasLength(9));

    await tester.tap(find.text('근무 내보내기'));
    await tester.pumpAndSettle();
    expect(duty.duties.isOn, isFalse);
    expect(duty.phone.events, isEmpty);
    expect(findText('‘듀잇 근무’ 캘린더만 지웠어요. 다른 일정은 그대로예요'), findsOneWidget);
    expect(find.text('근무 이름'), findsNothing);
    await settle(tester);
  });

  testWidgets('says what to do where the phone does not allow it', (
    tester,
  ) async {
    await open(
      tester,
      before: (duty) => duty.phone.permission = CalendarPermissionStatus.denied,
    );
    await tester.tap(find.text('근무 내보내기'));
    await tester.pumpAndSettle();
    expect(duty.duties.isOn, isFalse);
    expect(findText('캘린더 접근을 허용해야 넣을 수 있어요'), findsOneWidget);
    expect(find.text('설정 열기'), findsOneWidget);
    await settle(tester);

    duty.phone.permission = CalendarPermissionStatus.granted;
    await tester.tap(find.text('근무 내보내기'));
    await tester.pumpAndSettle();
    await settle(tester);
    duty.phone.permission = CalendarPermissionStatus.denied;
    await duty.duties.update();
    await tester.pumpAndSettle();
    expect(find.text('캘린더 접근이 꺼져 있어요'), findsOneWidget);
  });

  testWidgets('each calendar of the phone can stay out of the one here', (
    tester,
  ) async {
    await open(tester);
    expect(findText('이 기기에만 있어요 · 12월에 2개'), findsOneWidget);
    expect(findText('iCloud · 12월에 1개'), findsOneWidget);
    // Both weeks have it, on each of its days.
    expect(onStage('여행'), findsNWidgets(4));

    await tester.tap(find.text('가족'));
    await tester.pumpAndSettle();
    expect(duty.settings.hiddenDeviceCalendars.value, ['family']);
    expect(onStage('여행'), findsNWidgets(2));
    await tester.tap(find.text('가족'));
    await tester.pumpAndSettle();
    expect(duty.settings.hiddenDeviceCalendars.value, isEmpty);

    await tester.tap(find.text('일정 가져오기'));
    await tester.pumpAndSettle();
    expect(duty.settings.includeDeviceEvents.value, isFalse);
    expect(onStage('엄마 생신'), findsOneWidget);
    expect(find.text('듀잇에서 볼 캘린더'), findsNothing);
  });

  testWidgets('a calendar that is off on the phone can be on here', (
    tester,
  ) async {
    await open(
      tester,
      before: (duty) {
        duty.phoneCalendar
          ..calendars = [
            const Calendar(
              id: 'ward',
              name: '병동',
              readOnly: false,
              accountName: 'me@example.com',
              hidden: true,
            ),
            ...duty.phoneCalendar.calendars,
          ]
          ..events = [
            ...duty.phoneCalendar.events,
            _event('회식', 8, calendarId: 'ward'),
          ];
      },
    );
    // It is the last of them.
    expect(findText('폰에서는 꺼 둔 캘린더예요 · 12월에 1개'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('병동')).dy,
      greaterThan(tester.getTopLeft(find.text('가족')).dy),
    );
    expect(onStage('회식'), findsOneWidget);
    await tester.tap(find.text('병동'));
    await tester.pumpAndSettle();
    expect(duty.settings.shownDeviceCalendars.value, ['ward']);
    expect(onStage('회식'), findsNWidgets(2));
    await tester.tap(find.text('병동'));
    await tester.pumpAndSettle();
    expect(duty.settings.shownDeviceCalendars.value, isEmpty);
    expect(duty.settings.hiddenDeviceCalendars.value, ['ward']);
    expect(onStage('회식'), findsOneWidget);
  });

  testWidgets('tells that somebody deleted the calendar', (tester) async {
    await open(tester);
    await duty.duties.connect();
    await duty.phone.deleteCalendar(duty.store.phoneCalendarId.value!);
    await duty.duties.update();
    await tester.pumpAndSettle();
    expect(findTextContaining('캘린더가 폰에 없어서 내보내기를 껐어요'), findsOneWidget);
  });

  testWidgets('what the calendar shows leads to it', (tester) async {
    await open(tester, show: CalendarLayersSheet.show);
    await tapDown(tester, find.text('캘린더 연결'));
    expect(find.byType(CalendarLinkStage), findsOneWidget);
  });
}
