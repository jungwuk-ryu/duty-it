import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_week.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;
  late BuildContext page;

  tearDown(closeDutySpace);

  Future<void> begin(WidgetTester tester) async {
    duty = await DutySpaceFixture.open(
      ids: 'D D E E O O D D E E O O D D N N O O E E D D O O D D E E O O D',
    );
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    // Nothing goes to the phone here.
    duty.phoneCalendar
      ..isAllowed = false
      ..asked = 1;
    await pumpDutyPage(tester, const SizedBox.expand());
    page = tester.element(find.byType(SizedBox).first);
  }

  Future<void> put(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(AppNormalButton, '넣기');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(PlanSheet), findsNothing);
  }

  /// Lets the snack bar go, whose queue outlives a test.
  Future<void> waitOut(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  group('from a day of the roster', () {
    testWidgets('one is put on it', (tester) async {
      await begin(tester);
      unawaited(DutyDaySheet.show(page, dutyDate('2026-12-24')));
      await tester.pumpAndSettle();
      await tapDown(tester, findText('일정 넣기'));
      expect(
        tester.widget<PlanWeek>(find.byType(PlanWeek)).plan.day,
        dutyDate('2026-12-24'),
      );
      await put(tester, '저녁 7시 동기 모임');
      expect(find.text('12월 24일 (목)'), findsOneWidget);
      expect(find.text('동기 모임'), findsOneWidget);
      expect(find.text('19:00'), findsOneWidget);
      await waitOut(tester);

      // It is changed where it stands.
      await tapDown(tester, find.text('동기 모임'));
      expect(find.text('일정 고치기'), findsOneWidget);
    });

    testWidgets('the sheet goes along to another day', (tester) async {
      await begin(tester);
      unawaited(DutyDaySheet.show(page, dutyDate('2026-12-24')));
      await tester.pumpAndSettle();
      await tapDown(tester, findText('일정 넣기'));
      await put(tester, '1월 2일 부산 1박 2일');
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(find.text('1월 2일 (토)'), findsOneWidget);
      expect(find.text('부산'), findsOneWidget);
      expect(duty.space.openedDay.value, dutyDate('2027-01-02'));
      expect(duty.calendar.selectedDay, dutyDate('2027-01-02'));
      await waitOut(tester);

      await tester.tap(find.byTooltip('다음 날'));
      await tester.pumpAndSettle();
      expect(find.text('1월 3일 (일)'), findsOneWidget);
      expect(find.text('부산'), findsOneWidget);
    });
  });

  group('from the plus', () {
    Future<void> open(WidgetTester tester) async {
      unawaited(
        DutyAddSheet.show(
          page,
          visit: const AssistantVisit(screen: 'CALENDAR'),
        ),
      );
      await tester.pumpAndSettle();
      await tapDown(tester, findText('일정 넣기'));
    }

    DateTime opened(WidgetTester tester) =>
        tester.widget<PlanWeek>(find.byType(PlanWeek)).plan.day;

    testWidgets('it begins with the day the calendar is on', (tester) async {
      await begin(tester);
      duty.calendar.showDay(dutyDate('2026-12-18'));
      await open(tester);
      expect(opened(tester), dutyDate('2026-12-18'));
      expect(duty.tabs.opened, isEmpty);
      await put(tester, '저녁 7시 동기 모임');
      // To see where it went.
      expect(duty.tabs.opened, [MainViewController.dutyCalendar]);
      await waitOut(tester);
    });

    testWidgets('but not with one that is over', (tester) async {
      await begin(tester);
      duty.calendar.showDay(dutyDate('2026-11-18'));
      await open(tester);
      expect(opened(tester), dutyDate('2026-12-08'));
      Navigator.of(page).pop();
      await tester.pumpAndSettle();
      expect(duty.tabs.opened, isEmpty);
    });
  });

  group('from the calendar', () {
    Future<void> open(WidgetTester tester) async {
      // Nobody with a roster has this calendar.
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
      duty.settings.calendarBookmarkedOnly.value = false;
      final month = duty.space.openMonth(dutyDate('2026-12-01'));
      // The page before would stay up.
      await tester.pumpWidget(const SizedBox());
      await pumpDutyPage(
        tester,
        SingleChildScrollView(child: CalendarAgenda(controller: month)),
      );
    }

    testWidgets('it goes on the day that is chosen', (tester) async {
      await begin(tester);
      duty.calendar.showDay(dutyDate('2026-12-18'));
      await open(tester);
      expect(find.text('일정 없음'), findsOneWidget);
      final button = tester.getSize(find.byTooltip('일정 넣기'));
      expect(button.width, greaterThanOrEqualTo(44));
      expect(button.height, greaterThanOrEqualTo(44));

      await tester.tap(find.byTooltip('일정 넣기'));
      await tester.pumpAndSettle();
      await put(tester, '저녁 7시 동기 모임');
      expect(find.text('일정 없음'), findsNothing);
      expect(find.text('동기 모임'), findsOneWidget);
      await waitOut(tester);

      await tester.tap(find.text('동기 모임'));
      await tester.pumpAndSettle();
      await tapDown(tester, find.text('지우기'));
      expect(find.text('일정 없음'), findsOneWidget);
      expect(findText('일정을 지웠어요'), findsOneWidget);
      await waitOut(tester);
    });

    testWidgets('a phone that keeps none has no sign for it', (tester) async {
      await begin(tester);
      await Get.delete<PlanBook>(force: true);
      await open(tester);
      expect(find.byTooltip('일정 넣기'), findsNothing);
      expect(find.text('일정 없음'), findsOneWidget);
    });

    testWidgets('one over several days is on each of them', (tester) async {
      await begin(tester);
      await duty.plans.change(
        'trip',
        Plan(title: '부산', day: dutyDate('2026-12-18'), nights: 2),
      );
      for (final (day, isOn) in [
        ('2026-12-17', false),
        ('2026-12-18', true),
        ('2026-12-20', true),
        ('2026-12-21', false),
      ]) {
        duty.calendar.showDay(dutyDate(day));
        await open(tester);
        expect(
          find.text('부산'),
          isOn ? findsOneWidget : findsNothing,
          reason: day,
        );
      }
    });
  });
}
