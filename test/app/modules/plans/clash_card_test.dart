// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/plans/widgets/clash_card.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_line.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

/// ```
///  8  9 10 11 12 13 14 15 16 17 18
///  D  E  E  N  N  O  O  D  D  V  T
/// ```
const _ids = 'D D E E O O D D E E N N O O D D V T';

Event _event(int id, String title, int day, {bool isBookmarked = true}) =>
    Event(
      id: id,
      title: title,
      eventTypeCode: 'CONFERENCE',
      startAt: DateTime.utc(2026, 12, day, 1),
      endAt: DateTime.utc(2026, 12, day, 8),
      isBookmarked: isBookmarked,
    );

/// Keeps a bookmark as the server would.
class _Home extends GetxController implements HomeViewController {
  @override
  Future<void> onBookmarkButtonClick(Rx<Event> event) async => event.value =
      event.value.copyWith(isBookmarked: !event.value.isBookmarked);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Events extends ApiClient {
  @override
  void onInit() {}

  @override
  Future<void> increaseViewCount(int eventId) async {}

  @override
  Future<RequestResult<EventDetail>> getEventDetail(int eventId) async =>
      RequestSuccess(
        EventDetail(
          event: _event(eventId, '간호 학술대회', 15),
          status: 'RECRUITING',
          viewCount: 0,
        ),
      );
}

void main() {
  late DutySpaceFixture duty;

  setUpAll(() async {
    // The page of an event counts that it was looked at.
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/firebase_analytics'),
          (_) async => null,
        );
  });
  tearDown(closeDutySpace);

  Future<void> show(
    WidgetTester tester, {
    List<Event> events = const [],
    Map<int, (String, String)> onPhone = const {},
    Widget? page,
  }) async {
    duty = await DutySpaceFixture.open(ids: _ids);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    duty.calendar.data = CalendarMonthData(
      settled: true,
      events: events,
      deviceEvents: [
        for (final MapEntry(key: day, value: (title, hours)) in onPhone.entries)
          phoneEvent(title, DateTime.utc(2026, 12, day), hours: hours),
      ],
    );
    await pumpDutyPage(
      tester,
      page ??
          Material(
            child: SingleChildScrollView(
              child: ClashCard(month: DateTime(2026, 12)),
            ),
          ),
    );
  }

  Finder card() => find.byType(DutyCard);

  testWidgets('tells what one has to work instead of', (tester) async {
    await show(
      tester,
      events: [
        _event(1, '간호 학술대회', 15),
        _event(2, '심전도 세미나', 16, isBookmarked: false),
      ],
      onPhone: {
        10: ('치과', '16:00-17:00'),
        // Not work, but the sleep after it.
        13: ('은행', '10:00-10:30'),
        14: ('산책', '14:00-15:00'),
        // Over by now.
        8: ('약국', '09:00-10:00'),
      },
    );
    expect(find.text('근무와 겹치는 일정이 2개 있어요'), findsOneWidget);
    expect(findText('10일 (목) 16:00 · 이브닝 근무와 겹쳐요'), findsOneWidget);
    expect(findText('15일 (화) 10:00 · 데이 근무와 겹쳐요'), findsOneWidget);
    for (final title in ['심전도 세미나', '은행', '산책', '약국']) {
      expect(find.text(title), findsNothing);
    }

    await tester.tap(find.text('치과'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    expect(find.text('12월 10일 (목)'), findsOneWidget);
  });

  testWidgets('goes once they know, and is back for another one', (
    tester,
  ) async {
    await show(
      tester,
      onPhone: {10: ('치과', '16:00-17:00'), 14: ('산책', '14:00-15:00')},
    );
    expect(find.text('근무와 겹치는 일정이 있어요'), findsOneWidget);
    await tester.tap(find.text('확인했어요'));
    await tester.pumpAndSettle();
    expect(card(), findsNothing);

    // The roster changes, and only what is new is told.
    duty.store.setDuties({dutyDate('2026-12-14'): 'D'});
    await tester.pumpAndSettle();
    expect(find.text('근무와 겹치는 일정이 있어요'), findsOneWidget);
    expect(find.text('산책'), findsOneWidget);
    expect(find.text('치과'), findsNothing);
  });

  testWidgets('tells an event in the month it is in', (tester) async {
    // One can still sign up for it in this one.
    final event = _event(1, '간호 학술대회', 15).copyWith(
      startAt: DateTime.utc(2027, 1, 14, 1),
      endAt: DateTime.utc(2027, 1, 14, 8),
      recruitmentEndAt: DateTime.utc(2026, 12, 18, 9),
    );
    await show(tester, events: [event]);
    duty.store.setDuties({dutyDate('2027-01-14'): 'D'});
    await tester.pumpAndSettle();
    expect(card(), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pumpDutyPage(
      tester,
      Material(
        child: SingleChildScrollView(child: ClashCard(month: DateTime(2027))),
      ),
    );
    expect(findText('14일 (목) 10:00 · 데이 근무와 겹쳐요'), findsOneWidget);
  });

  testWidgets('leads to a day that shows the event, or to the event', (
    tester,
  ) async {
    await show(tester, events: [_event(1, '간호 학술대회', 15)]);
    await Get.delete<ApiClient>(force: true);
    Get.put<ApiClient>(_Events());
    // The calendar of a nurse leaves events out, this card does not.
    expect(duty.calendar.layers.eventDays, isFalse);
    await tester.tap(find.text('간호 학술대회'));
    await tester.pumpAndSettle();
    expect(find.byType(EventDetailView), findsOneWidget);
    expect(find.byType(DutyDaySheet), findsNothing);
    Get.back<void>();
    await tester.pumpAndSettle();

    duty.calendar.toggleLayer(CalendarLayer.eventDays);
    await tester.pumpAndSettle();
    await tester.tap(find.text('간호 학술대회'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    expect(find.byType(CalendarEntryCard), findsOneWidget);
  });

  testWidgets('a class every week is one thing', (tester) async {
    await show(tester);
    duty.store.setDuties({
      for (final day in ['09', '16', '23']) dutyDate('2026-12-$day'): 'E',
    });
    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        for (final day in [9, 16])
          phoneEvent(
            '필라테스',
            DateTime.utc(2026, 12, day),
            hours: '19:00-20:00',
            series: 'pilates',
          ),
      ],
    );
    duty.phoneCalendar.revision.value += 1;
    await tester.pumpAndSettle();
    expect(find.text('근무와 겹치는 일정이 있어요'), findsOneWidget);
    expect(findText('9, 16일 · 이브닝 근무와 겹쳐요'), findsOneWidget);
    await tester.tap(find.text('확인했어요'));
    await tester.pumpAndSettle();

    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        phoneEvent(
          '필라테스',
          DateTime.utc(2026, 12, 23),
          hours: '19:00-20:00',
          series: 'pilates',
        ),
      ],
    );
    duty.phoneCalendar.revision.value += 1;
    await tester.pumpAndSettle();
    expect(card(), findsNothing);
  });

  testWidgets('says that several days are partly at work', (tester) async {
    await show(tester);
    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        phoneEvent('제주 여행', DateTime(2026, 12, 13), to: DateTime(2026, 12, 15)),
      ],
    );
    duty.phoneCalendar.revision.value += 1;
    await tester.pumpAndSettle();
    expect(findText('13–15일 · 3일 중 하루가 근무예요'), findsOneWidget);
    // The day that is in the way.
    await tester.tap(find.text('제주 여행'));
    await tester.pumpAndSettle();
    expect(find.text('12월 15일 (화)'), findsOneWidget);
  });

  testWidgets('shows a few of many at first', (tester) async {
    await show(
      tester,
      onPhone: {
        for (final (index, day) in [9, 10, 15, 16].indexed)
          day: ('일정 $index', '14:00-16:00'),
        11: ('일정 4', '23:00-23:30'),
      },
    );
    expect(find.text('근무와 겹치는 일정이 5개 있어요'), findsOneWidget);
    expect(find.textContaining('일정 '), findsNWidgets(3));
    await tester.tap(find.text('2개 더 보기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('일정 '), findsNWidgets(5));
    expect(find.textContaining('더 보기'), findsNothing);
    await tester.tap(find.text('확인했어요'));
    await tester.pumpAndSettle();
    expect(card(), findsNothing);
  });

  testWidgets('nobody knows of what was not shown to them', (tester) async {
    await show(
      tester,
      onPhone: {
        for (final (index, day) in [9, 10, 15, 16].indexed)
          day: ('일정 $index', '14:00-16:00'),
        11: ('일정 4', '23:00-23:30'),
      },
    );
    await tester.tap(find.text('확인했어요'));
    await tester.pumpAndSettle();
    expect(find.text('근무와 겹치는 일정이 2개 있어요'), findsOneWidget);
    expect(find.textContaining('일정 '), findsNWidgets(2));
  });

  testWidgets('a single one more is not worth hiding', (tester) async {
    await show(
      tester,
      onPhone: {
        for (final (index, day) in [9, 10, 15, 16].indexed)
          day: ('일정 $index', '14:00-16:00'),
      },
    );
    expect(find.textContaining('일정 '), findsNWidgets(4));
    expect(find.textContaining('더 보기'), findsNothing);
  });

  group('the calendar', () {
    testWidgets('has it under the month on screen', (tester) async {
      await show(
        tester,
        onPhone: {10: ('치과', '16:00-17:00')},
        page: const DutyCalendarView(),
      );
      await tester.scrollUntilVisible(
        find.byType(ClashCard),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('근무와 겹치는 일정이 있어요'), findsOneWidget);
    });

    testWidgets('has none for a month without a roster', (tester) async {
      await show(tester, page: const DutyCalendarView());
      duty.calendar.showMonth(DateTime(2027));
      await tester.pumpAndSettle();
      expect(find.byType(ClashCard), findsNothing);
    });
  });

  group('the list of a day', () {
    testWidgets('says it of the appointment itself', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(
        tester,
        onPhone: {10: ('치과', '16:00-17:00'), 13: ('은행', '10:00-10:30')},
        page: const SizedBox.expand(),
      );
      final page = tester.element(find.byType(SizedBox).first);
      // Days and hours here are those of the phone, wherever it is.
      final [dentist, bank] = [
        for (final event in duty.calendar.data.deviceEvents)
          CalendarEntry.forDeviceEvent(event),
      ];
      unawaited(DutyDaySheet.show(page, dentist.startDay));
      await tester.pumpAndSettle();
      expect(findText('이브닝 근무와 겹쳐요'), findsOneWidget);
      expect(
        find.semantics.byLabel(
          RegExp(r'치과, \d\d:\d\d ~ \d\d:\d\d, 이브닝 근무와 겹쳐요'),
        ),
        findsOne,
      );
      Navigator.of(page).pop();
      await tester.pumpAndSettle();

      // The sleep after a night, too, which the card leaves out.
      unawaited(DutyDaySheet.show(page, bank.startDay));
      await tester.pumpAndSettle();
      expect(findText('나이트 마치고 자는 시간이에요'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('follows the bookmark of an event', (tester) async {
      await show(
        tester,
        page: Material(
          child: CalendarEntryCard(
            CalendarEntry.forEvent(_event(1, '간호 학술대회', 15)).single,
          ),
        ),
      );
      await Get.delete<HomeViewController>(force: true);
      Get.put<HomeViewController>(_Home());
      expect(findText('데이 근무와 겹쳐요'), findsOneWidget);
      await tester.tap(find.byTooltip('북마크 해제'));
      await tester.pumpAndSettle();
      expect(find.byType(FitWords), findsNothing);
      await tester.tap(find.byTooltip('북마크 저장'));
      await tester.pumpAndSettle();
      expect(find.byType(FitWords), findsOneWidget);
    });
  });
}
