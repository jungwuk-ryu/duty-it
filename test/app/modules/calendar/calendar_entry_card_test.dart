import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_device_calendar.dart';
import '../../../helpers/shown_text.dart';

const _host = {'id': 1, 'name': '대한간호협회'};

Event _event(Map<String, Object> json) =>
    Event.fromJson({'id': 1, 'title': '봉사자 모집', ...json});

final _job = JobPosting(
  id: 7,
  title: '병동 간호사',
  companyName: '듀잇병원',
  postedAt: DateTime(2026, 12, 1),
  expiresAt: DateTime(2026, 12, 15, 23, 59),
);

Future<void> _show(WidgetTester tester, Widget card) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: card),
  ),
);

void main() {
  group('event time text', () {
    test('a one-day event shows only its times', () {
      expect(
        eventTimeText(DateTime(2026, 12, 12, 15), DateTime(2026, 12, 12, 17)),
        '15:00 ~ 17:00',
      );
      expect(
        eventTimeText(
          DateTime(2026, 12, 12, 9, 30),
          DateTime(2026, 12, 12, 9, 30),
        ),
        '09:30',
      );
    });

    test('a whole day reads as all day', () {
      expect(
        eventTimeText(DateTime(2026, 12, 12), DateTime(2026, 12, 12, 23, 59)),
        '하루 종일',
      );
      expect(
        eventTimeText(DateTime(2026, 12, 12), DateTime(2026, 12, 12)),
        '하루 종일',
      );
    });

    test('an evening until midnight ends with its day', () {
      expect(
        eventTimeText(
          DateTime(2026, 12, 12, 22),
          DateTime(2026, 12, 12, 23, 59),
        ),
        '22:00 ~ 24:00',
      );
    });

    test('an event over several days names both ends', () {
      expect(
        eventTimeText(DateTime(2026, 12, 12, 15), DateTime(2026, 12, 14, 17)),
        '12월 12일 (토) 15:00 ~ 12월 14일 (월) 17:00',
      );
      expect(
        eventTimeText(DateTime(2026, 12, 12), DateTime(2026, 12, 14, 23, 59)),
        '12월 12일 (토) ~ 12월 14일 (월)',
      );
      expect(
        eventTimeText(
          DateTime(2026, 12, 12, 19),
          DateTime(2026, 12, 14, 23, 59),
        ),
        '12월 12일 (토) 19:00 ~ 12월 14일 (월)',
      );
    });
  });

  group('entry detail text', () {
    test(
      'a deadline names its time, the event on another day, and the host',
      () {
        final deadline = CalendarEntry.forEvent(
          _event({
            'startAt': '2026-12-20T10:00:00',
            'recruitmentEndAt': '2026-12-08T18:00:00',
            'host': _host,
          }),
          eventDays: false,
        ).single;

        expect(entryDetailText(deadline), '18:00 마감 · 행사 12월 20일 · 대한간호협회');
      },
    );

    test('a deadline at the end of the event day names only the host', () {
      final deadline = CalendarEntry.forEvent(
        _event({
          'startAt': '2026-12-08T10:00:00',
          'recruitmentEndAt': '2026-12-08T23:59:00',
          'host': _host,
        }),
        eventDays: false,
      ).single;

      expect(entryDetailText(deadline), '대한간호협회');
    });

    test('an opening names when it opens and closes', () {
      final opening = CalendarEntry.forEvent(
        _event({
          'recruitmentStartAt': '2026-12-01T09:00:00',
          'recruitmentEndAt': '2026-12-08T18:00:00',
        }),
      ).first;

      expect(opening.type, CalendarEntryType.recruitmentStart);
      expect(entryDetailText(opening), '09:00 시작 · 12월 8일 마감');
    });

    test('event days show their times, or when a program ends', () {
      final day = CalendarEntry.forEvent(
        _event({
          'startAt': '2026-12-12T15:00:00',
          'endAt': '2026-12-12T17:00:00',
        }),
      ).single;
      final program = CalendarEntry.forEvent(
        _event({
          'startAt': '2026-12-01T00:00:00',
          'endAt': '2026-12-31T23:59:00',
          'host': _host,
        }),
      ).single;

      expect(entryDetailText(day), '15:00 ~ 17:00');
      expect(entryDetailText(program), '12월 31일까지 · 대한간호협회');
    });

    test('a new posting says when it closes and who posted it', () {
      final posted = CalendarEntry.forJob(_job).first;
      final untilFilled = CalendarEntry.forJob(
        _job.copyWith(expiresAt: null, closeType: JobCloseType.onHire),
      ).single;

      expect(entryDetailText(posted), '12월 15일 마감 · 듀잇병원');
      expect(entryDetailText(untilFilled), '채용시 마감 · 듀잇병원');
    });

    test("a posting's deadline names only who posted it", () {
      expect(entryDetailText(CalendarEntry.forJob(_job).last), '듀잇병원');
    });
  });

  testWidgets('a card is a button naming its kind, title and time', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final entry = CalendarEntry.forEvent(
      _event({
        'startAt': '2026-12-12T15:00:00',
        'endAt': '2026-12-12T17:00:00',
      }),
    ).single;
    await _show(tester, CalendarEntryCard(entry));

    expect(
      tester.getSemantics(find.bySemanticsLabel('행사, 봉사자 모집, 15:00 ~ 17:00')),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        label: '행사, 봉사자 모집, 15:00 ~ 17:00',
      ),
    );
    expect(find.byTooltip('북마크 저장'), findsOneWidget);
    expect(
      tester.getSize(find.byType(CalendarEntryCard)).height,
      greaterThanOrEqualTo(CalendarEntryCard.minHeight),
    );
    semantics.dispose();
  });

  testWidgets('a program running on through the day reads as ongoing', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final entry = CalendarEntry.forEvent(
      _event({
        'startAt': '2026-12-01T00:00:00',
        'endAt': '2026-12-31T23:59:00',
      }),
    ).single;
    await _show(tester, CalendarEntryCard(entry, kind: '진행 중인 행사'));

    expect(
      find.bySemanticsLabel('진행 중인 행사, 봉사자 모집, 12월 31일까지'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets("an event of the device's calendar has no bookmark", (
    tester,
  ) async {
    await _show(
      tester,
      CalendarEntryCard(
        CalendarEntry(
          type: CalendarEntryType.device,
          title: '치과',
          startDate: DateTime(2026, 12, 12, 10),
          endDate: DateTime(2026, 12, 12, 11),
          deviceEventId: 'device-1',
        ),
      ),
    );

    expect(find.byType(IconButton), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
  });

  testWidgets("an event gone from the device's calendar says so", (
    tester,
  ) async {
    Get.put(CalendarService(plugin: FakeDeviceCalendar()));
    addTearDown(Get.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        // As in main.dart, where snackbars find an overlay above the navigator.
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        home: Scaffold(
          body: CalendarEntryCard(
            CalendarEntry(
              type: CalendarEntryType.device,
              title: '치과',
              startDate: DateTime(2026, 12, 12, 10),
              endDate: DateTime(2026, 12, 12, 11),
              deviceEventId: 'device-1',
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('치과'));
    await tester.pump();
    expect(findTextContaining('일정을 열지 못했어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
