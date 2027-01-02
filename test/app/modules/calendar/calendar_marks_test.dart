import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_filter_bar.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/views/main_view.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_event_server.dart';
import '../../../helpers/main_tabs.dart';
import '../../../helpers/memory_box.dart';

/// What the calendar of somebody without a roster tells of its days.
void main() {
  mockAnalytics();
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  // Always to come, so that nothing has lost its color.
  final month = DateTime(DateTime.now().year + 1, 3);
  DateTime day(int of) => DateTime.utc(month.year, 3, of);
  String at(int of) => '${month.year}-03-${'$of'.padLeft(2, '0')}T10:00:00';

  late DutySpaceFixture duty;
  late MainTabs tabs;

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    duty = await DutySpaceFixture.open(ids: '');
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
    Get.delete<MainViewController>(force: true);
    tabs = Get.put<MainViewController>(
      MainTabs({MainViewController.calendar: const CalendarView()}),
    ) as MainTabs..changeTab(MainViewController.calendar);
    duty.calendar
      ..data = CalendarMonthData(
        settled: true,
        deviceEvents: [phoneEvent('실습', DateTime(month.year, 3, 11))],
        jobs: [
          JobPosting(
            id: 1,
            companyName: '이음',
            title: '신규 간호사 모집',
            expiresAt: DateTime(month.year, 3, 11, 18),
          ),
        ],
        events: [
          event(1, title: '세미나', start: at(9)),
          event(2, title: '공모전', start: null, opens: at(16), closes: at(18)),
        ],
      )
      ..showMonth(month)
      ..selectDay(day(11));
    await pumpDutyPage(tester, const MainView(), size: size);
  }

  final colors = AppPalette.light;
  Finder inWeeks(Finder finder) => find.descendant(
    of: find.byType(CustomCalendarWeekCell),
    matching: finder,
  );
  BoxDecoration markOf(WidgetTester tester, String label, {int at = 0}) =>
      tester
              .widget<DecoratedBox>(
                find
                    .ancestor(
                      of: inWeeks(find.text(label)).at(at),
                      matching: find.byType(DecoratedBox),
                    )
                    .first,
              )
              .decoration
          as BoxDecoration;

  testWidgets('a mark has the color of what it is about', (tester) async {
    await open(tester);
    // The light from above is at the top, its color at the foot.
    Color? fill(String label, {int at = 0}) =>
        markOf(tester, label, at: at).gradient?.colors.last;
    expect(fill('세미나'), colors.hueFill(CalendarHue.green));
    expect(fill('이음'), colors.hueFill(CalendarHue.blue));
    expect(fill('실습'), colors.hueFill(CalendarHue.gray));
    // What opens is paler than what closes.
    final closes = fill('공모전', at: 1)!;
    expect(closes, colors.hueFill(CalendarHue.red));
    expect(fill('공모전')!.withValues(alpha: closes.a), closes);
    expect(fill('공모전')!.a, lessThan(closes.a * .6));
  });

  testWidgets('the day tells of the same things in the same colors', (
    tester,
  ) async {
    await open(tester);
    duty.space.requestedDay.value = day(11);
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    Iterable<CalendarHue?> hues() => tester
        .widgetList<CalendarEntryCard>(find.byType(CalendarEntryCard))
        .map((card) => card.hue);
    expect(hues(), unorderedEquals([CalendarHue.blue, CalendarHue.gray]));
    duty.space.requestedDay.value = day(16);
    await tester.pumpAndSettle();
    expect(hues(), [CalendarHue.red]);
  });

  testWidgets('a day opens with what it has, and nothing of a roster', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(
      find.bySemanticsLabel(RegExp('^${month.year}년 3월 11일')).first,
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(DutyDaySheet);
    Finder inSheet(Finder finder) =>
        find.descendant(of: sheet, matching: finder);
    expect(inSheet(find.byType(CalendarEntryCard)), findsNWidgets(2));
    for (final ofRoster in ['근무', '희망 오프', '휴식', '알람']) {
      expect(inSheet(find.textContaining(ofRoster)), findsNothing);
    }
    expect(inSheet(find.text('일정 넣기')), findsOneWidget);
  });

  testWidgets('a day without anything leads to the next that has', (
    tester,
  ) async {
    await open(tester);
    duty.space.requestedDay.value = day(10);
    await tester.pumpAndSettle();
    final sheet = find.byType(DutyDaySheet);
    expect(find.text('일정 없음'), findsOneWidget);
    await tester.tap(
      find.descendant(of: sheet, matching: find.byType(TextButton)).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sheet, matching: find.byType(CalendarEntryCard)),
      findsNWidgets(2),
    );
  });

  testWidgets('something can be put down for the chosen day', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('일정 넣기'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanSheet), findsOneWidget);
  });

  testWidgets('each color can be taken off the month', (tester) async {
    await open(tester);
    Finder toggle(String name) => find.descendant(
      of: find.byType(CalendarFilterBar),
      matching: find.bySemanticsLabel(name),
    );
    for (final (name, mark) in [('모집', '공모전'), ('행사', '세미나'), ('채용', '이음')]) {
      expect(inWeeks(find.text(mark)), findsWidgets);
      final button = toggle(name);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(inWeeks(find.text(mark)), findsNothing, reason: name);
    }
    expect(duty.space.deviceCalendar.isOn, isTrue);
    await tester.tap(toggle('내 일정'));
    await tester.pumpAndSettle();
    expect(duty.space.deviceCalendar.isOn, isFalse);
  });

  testWidgets('a day without room for names still tells what kinds it has', (
    tester,
  ) async {
    await open(tester, size: const Size(320, 480));
    expect(inWeeks(find.textContaining('+')), findsNothing);
    final dots = inWeeks(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.constraints == BoxConstraints.tight(const Size.square(6)),
      ),
    );
    expect(
      tester
          .widgetList<Container>(dots)
          .map((dot) => (dot.decoration! as BoxDecoration).color),
      unorderedEquals([
        colors.hueInk(CalendarHue.blue),
        colors.hueInk(CalendarHue.gray),
      ]),
    );
  });

  testWidgets('its tab goes back to today, and to the top', (tester) async {
    await open(tester, size: const Size(390, 600));
    final back = find.bySemanticsLabel('오늘로');
    expect(back, findsOneWidget);
    double top() =>
        tester.getRect(find.byType(CustomCalendarWeekCell).first).top;
    final atRest = top();
    await tester.drag(
      find.byType(CustomCalendarWeekCell).at(2),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(top(), lessThan(atRest - 20));
    tabs.changeTab(MainViewController.calendar);
    await tester.pumpAndSettle();
    expect(duty.calendar.isTodaySelected, isTrue);
    expect(back, findsNothing);
    // A month of six weeks begins a little higher.
    expect(top(), closeTo(atRest, 8));
  });
}
