import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_event.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_event_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CalendarEvent _event(DateTime start, DateTime end) => CalendarEvent(
  title: '봉사자 모집',
  startDate: start,
  endDate: end,
  color: AppColors.cal2,
  url: 'https://www.dutyit.net',
);

void main() {
  group('event time text', () {
    test('a one-day event shows only its times', () {
      expect(
        eventTimeText(
          _event(DateTime(2026, 12, 12, 15), DateTime(2026, 12, 12, 17)),
        ),
        '15:00 ~ 17:00',
      );
      expect(
        eventTimeText(
          _event(DateTime(2026, 12, 12, 9, 30), DateTime(2026, 12, 12, 9, 30)),
        ),
        '09:30',
      );
    });

    test('a whole day reads as all day', () {
      expect(
        eventTimeText(
          _event(DateTime(2026, 12, 12), DateTime(2026, 12, 12, 23, 59)),
        ),
        '하루 종일',
      );
      expect(
        eventTimeText(_event(DateTime(2026, 12, 12), DateTime(2026, 12, 12))),
        '하루 종일',
      );
    });

    test('an event over several days names both ends', () {
      expect(
        eventTimeText(
          _event(DateTime(2026, 12, 12, 15), DateTime(2026, 12, 14, 17)),
        ),
        '12월 12일 (토) 15:00 ~ 12월 14일 (월) 17:00',
      );
      expect(
        eventTimeText(
          _event(DateTime(2026, 12, 12), DateTime(2026, 12, 14, 23, 59)),
        ),
        '12월 12일 (토) ~ 12월 14일 (월)',
      );
    });
  });

  testWidgets('an event card is one button with its title and time', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CustomCalendarEventCard(
            _event(DateTime(2026, 12, 12, 15), DateTime(2026, 12, 12, 17)),
          ),
        ),
      ),
    );

    final card = find.byType(CustomCalendarEventCard);
    expect(
      tester.getSemantics(card),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        label: '봉사자 모집\n15:00 ~ 17:00',
      ),
    );
    expect(tester.getSize(card).height, greaterThanOrEqualTo(64));
    semantics.dispose();
  });

  testWidgets('a free day reads as a note, not a button', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: CustomCalendarEventCard(null)),
      ),
    );

    expect(
      tester.getSemantics(find.text('일정 없음')),
      isNot(isSemantics(isButton: true)),
    );
    expect(find.byType(InkWell), findsNothing);
    semantics.dispose();
  });
}
