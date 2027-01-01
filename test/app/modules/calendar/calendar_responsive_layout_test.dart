import 'dart:ui' show SemanticsAction;

import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_filter_bar.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_month.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_day_header.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_page.dart';

void main() {
  setUp(() => openCalendarPage(DateTime(2026, 8)));

  Future<void> show(
    WidgetTester tester,
    Size size, {
    double scale = 1,
    double bottomInset = 0,
    DuoLayoutData layout = const DuoLayoutData(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
            padding: EdgeInsets.only(bottom: bottomInset),
            viewPadding: EdgeInsets.only(bottom: bottomInset),
          ),
          child: DuoLayoutScope(
            data: layout,
            child: const Scaffold(body: CalendarView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Some are followed by the name of a holiday.
  Finder dateOf(int day) =>
      find.bySemanticsLabel(RegExp('^2026년 8월 $day일(,|\$)'));
  Finder title(String day) => find.text(day, findRichText: true);

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'all six-week month dates remain tappable in short landscape at $scale text',
      (tester) async {
        await show(tester, const Size(944, 380), scale: scale);
        final last = dateOf(31);
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(last.hitTestable(), findsOneWidget);
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(title('8월 31일  월요일'), findsOneWidget);
        final day = find.byWidgetPredicate(
          (widget) =>
              widget is DayHeader && widget.date == DateTime.utc(2026, 8, 31),
        );
        final text = find.descendant(of: day, matching: find.text('31'));
        final circle = find.descendant(
          of: day,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container && widget.decoration is BoxDecoration,
          ),
        );
        final textRect = tester.getRect(text);
        final circleRect = tester.getRect(circle);
        expect(circleRect.top, lessThanOrEqualTo(textRect.top));
        expect(circleRect.bottom, greaterThanOrEqualTo(textRect.bottom));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the first screen has all of the month, and what its day has', (
    tester,
  ) async {
    // The lowest a phone with a bar at its foot is, and a usual one.
    for (final (size, inset) in [
      (const Size(375, 667), 0.0),
      (const Size(390, 844), 34.0),
    ]) {
      await show(tester, size, bottomInset: inset);
      final foot = size.height - inset - 72;
      expect(tester.getRect(dateOf(31)).bottom, lessThan(foot));
      expect(
        tester.getRect(find.byType(CalendarFilterBar)).bottom,
        lessThan(foot),
      );
      expect(
        tester.getRect(find.text('일정 없음')).bottom,
        lessThan(foot),
        reason: '$size',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the month and its day scroll as one, without choosing a day', (
    tester,
  ) async {
    await show(tester, const Size(392, 420));
    final last = dateOf(31);
    await tester.drag(dateOf(12), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(title('8월 1일  토요일'), findsOneWidget);
    final node = tester.getSemantics(last);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester
        .renderObject(last)
        .owner!
        .semanticsOwner!
        .performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(title('8월 31일  월요일'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chosen day stays as the window becomes wide and narrow', (
    tester,
  ) async {
    await show(tester, const Size(392, 700));
    await tester.tap(dateOf(12));
    await tester.pumpAndSettle();
    Rect month() => tester.getRect(find.byType(CalendarMonth));
    Rect day() => tester.getRect(find.byType(CalendarAgenda));
    expect(day().top, greaterThan(month().bottom));

    await show(tester, const Size(944, 700));
    expect(title('8월 12일  수요일'), findsOneWidget);
    expect(day().left, greaterThanOrEqualTo(month().right));

    await show(tester, const Size(392, 700));
    expect(title('8월 12일  수요일'), findsOneWidget);
    expect(day().top, greaterThan(month().bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('what the day has can be scrolled out from behind the tab bar', (
    tester,
  ) async {
    await show(tester, const Size(392, 420), bottomInset: 100);
    await tester.drag(dateOf(12), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('일정 없음')).bottom, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Duo calendar and agenda stay on opposite sides of the fold', (
    tester,
  ) async {
    await show(
      tester,
      const Size(1000, 420),
      layout: const DuoLayoutData(
        isDuo: true,
        divisions: [Rect.fromLTWH(480, 0, 24, 420)],
        contentBounds: Rect.fromLTWH(0, 0, 1000, 420),
      ),
    );
    for (var day = 1; day <= 31; day++) {
      expect(tester.getRect(dateOf(day)).right, lessThanOrEqualTo(480));
    }
    expect(
      tester.getRect(find.byType(CalendarFilterBar)).right,
      lessThanOrEqualTo(480),
    );
    expect(tester.getRect(find.text('일정 없음')).left, greaterThanOrEqualTo(504));
    expect(tester.takeException(), isNull);
  });
}
