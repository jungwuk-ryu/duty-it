import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_months.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_chip.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/duty/widgets/wish_sheet.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

/// The phone of a nurse, whose calendar this is.
Future<DutySpaceFixture> _open({
  String now = '2026-12-08 12:00',
  String first = '2026-12-01',
  String ids = '',
  List<DutyType> types = const [],
}) async {
  final duty = await DutySpaceFixture.open(
    now: now,
    first: first,
    ids: ids,
    types: types,
  );
  duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
  return duty;
}

/// December 2026, from its first day on, a Tuesday.
const _december =
    'D D E E O O D '
    'D D E N N N O '
    'O E E E O O D '
    'D D N N O O E '
    'E D O';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  Finder cell(String spoken) => find.bySemanticsLabel(RegExp('^$spoken'));

  testWidgets('counts down to the next duty over the month', (tester) async {
    final duty = await _open(now: '2026-12-08 05:20', ids: _december);
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(tester.takeException(), isNull);
    expect(find.byType(NextDutyCard), findsOneWidget);
    expect(find.textContaining('데이'), findsWidgets);
    expect(cell('12월 8일 \\(화\\), 오늘, 데이 07:00부터'), findsOneWidget);
    // The day after the last of three nights.
    expect(
      cell('12월 14일 \\(월\\), 쉬는|12월 14일 \\(월\\), 오프, 나이트 회복일'),
      findsOneWidget,
    );
    // An evening on the 29th, a day on the 30th.
    expect(find.text('8h'), findsOneWidget);
    expect(cell('12월 30일 \\(수\\), 데이 07:00부터, 앞 근무와 휴식 8시간'), findsOneWidget);
    expect(cell('12월 25일 \\(금\\) 성탄절, 나이트'), findsOneWidget);
    expect(duty.store.records.hasUnsent, isTrue);
  });

  testWidgets('opens a day, steps through the next ones and closes', (
    tester,
  ) async {
    final duty = await _open(ids: _december);
    await pumpDutyPage(tester, const DutyCalendarView());
    await tester.tap(cell('12월 30일'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    expect(duty.space.openedDay.value, dutyDate('2026-12-30'));
    expect(find.text('12월 30일 (수)'), findsOneWidget);
    expect(find.text('22일 후'), findsOneWidget);
    expect(findTextContaining('권장 11시간보다 3시간 짧음'), findsOneWidget);
    // Nothing to write down about a day still ahead.
    expect(find.text('초과 근무'), findsNothing);
    expect(find.text('희망 오프'), findsOneWidget);

    await tester.tap(find.byTooltip('다음 날'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('다음 날'));
    await tester.pumpAndSettle();
    expect(find.text('1월 1일 (금)'), findsOneWidget);
    expect(find.text('24일 후 · 신정'), findsOneWidget);
    expect(find.text('아직 비어 있음'), findsOneWidget);
    // The calendar behind turned along.
    expect(duty.calendar.currentDate.month, 1);

    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsNothing);
    expect(duty.space.openedDay.value, isNull);
  });

  testWidgets('tells the day however far its sheet is scrolled', (
    tester,
  ) async {
    final duty = await _open(ids: _december);
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 560),
      moves: true,
    );
    await tester.tap(cell('12월 30일'));
    await tester.pumpAndSettle();
    final sheet = find.byType(DutyDaySheet);
    final page = find.descendant(
      of: sheet,
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(page.first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('12월 30일 (수)').hitTestable(), findsOneWidget);

    // The next day comes in after this one, from its top.
    await tester.fling(page.first, const Offset(-150, 0), 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('12월 30일 (수)'), findsOneWidget);
    expect(find.text('12월 31일 (목)'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('12월 30일 (수)'), findsNothing);
    expect(duty.space.openedDay.value, dutyDate('2026-12-31'));
    expect(
      tester.getTopLeft(page.first).dx,
      moreOrLessEquals(tester.getTopLeft(sheet).dx),
    );
    expect(
      tester
          .state<ScrollableState>(
            find
                .descendant(of: page.first, matching: find.byType(Scrollable))
                .first,
          )
          .position
          .pixels,
      0,
    );
    // A short pull leaves it there.
    await tester.drag(page.first, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(duty.space.openedDay.value, dutyDate('2026-12-31'));
  });

  testWidgets('a day’s duty is chosen and changed in its sheet', (
    tester,
  ) async {
    final duty = await _open();
    await pumpDutyPage(tester, const DutyCalendarView());
    await tester.tap(cell('12월 10일'));
    await tester.pumpAndSettle();
    // An empty day has the duties open at once.
    await tester.tap(
      find.descendant(
        of: find.byType(DutyDaySheet),
        matching: find.bySemanticsLabel(RegExp('^나이트')),
      ),
    );
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-12-10'), 'N');
    expect(find.text('23:00–07:00 · 8시간'), findsOneWidget);

    await tester.tap(find.text('바꾸기'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DutyDaySheet),
        matching: find.bySemanticsLabel(RegExp('^오프')),
      ),
    );
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-12-10'), 'O');
  });

  testWidgets('writes down when a shift ended and whether one ate', (
    tester,
  ) async {
    final duty = await _open(ids: _december);
    await pumpDutyPage(tester, const DutyCalendarView());
    await tester.tap(cell('12월 7일'));
    await tester.pumpAndSettle();
    expect(find.text('어제'), findsOneWidget);
    expect(find.text('안 적음'), findsOneWidget);
    await tester.tap(find.text('정시에 퇴근했어요'));
    await tester.pumpAndSettle();
    DutyDay written() => duty.store.roster.value.dayOf(dutyDate('2026-12-07'));
    expect(written().overtimeMinutes, 0);
    expect(find.text('15:00에 끝났어요'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(StepperRow),
        matching: find.byIcon(Icons.add_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(written().overtimeMinutes, 5);
    expect(find.text('15:05에 끝났어요'), findsOneWidget);
    await tester.tap(find.text('식사를 못 했어요'));
    await tester.pumpAndSettle();
    expect(written().mealSkipped, isTrue);
    await tester.tap(find.text('초과 근무 지우기'));
    await tester.pumpAndSettle();
    expect(written().overtimeMinutes, isNull);
  });

  testWidgets('says nothing false about a rest that is fine', (tester) async {
    await _open(ids: _december);
    await pumpDutyPage(tester, const DutyCalendarView());
    await tester.tap(cell('12월 2일'));
    await tester.pumpAndSettle();
    expect(findTextContaining('충분히 쉬었어요'), findsOneWidget);
    // On to the morning after the last of the nights.
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byTooltip('다음 날'));
      await tester.pumpAndSettle();
    }
    expect(find.text('나이트 회복일'), findsOneWidget);
  });

  group('standby', () {
    const standby = DutyType(
      id: 'c1',
      letter: '콜',
      name: '콜 대기',
      kind: DutyKind.call,
      startMinute: 18 * 60,
      endMinute: 8 * 60,
    );

    testWidgets('takes the times one was called in', (tester) async {
      final duty = await _open(
        first: '2026-12-07',
        ids: 'c1',
        types: const [standby],
      );
      await pumpDutyPage(tester, const DutyCalendarView());
      await tester.tap(cell('12월 7일'));
      await tester.pumpAndSettle();
      expect(find.text('불려 나간 시간만 근무로 계산'), findsOneWidget);
      await tester.tap(find.text('불려 나갔어요'));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(DutyDaySheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, '1200');
      await tester.enterText(fields.last, '1300');
      await tapDown(tester, find.text('적어 두기'));
      expect(find.textContaining('18:00–08:00'), findsWidgets);
      await tester.enterText(fields.first, '2100');
      await tester.enterText(fields.last, '2330');
      await tapDown(tester, find.text('적어 두기'));
      expect(duty.store.roster.value.dayOf(dutyDate('2026-12-07')).callOuts, [
        (start: 21 * 60, end: 23 * 60 + 30),
      ]);
      expect(find.text('21:00–23:30 불려 나감'), findsOneWidget);
      expect(find.text('2시간 30분 근무 · 야간 1시간 30분'), findsOneWidget);
      await tester.tap(find.byTooltip('21:00–23:30 기록 지우기'));
      await tester.pumpAndSettle();
      expect(
        duty.store.roster.value.dayOf(dutyDate('2026-12-07')).callOuts,
        isEmpty,
      );
    });

    testWidgets('has nothing to write before its day', (tester) async {
      await _open(first: '2026-12-09', ids: 'c1', types: const [standby]);
      await pumpDutyPage(tester, const DutyCalendarView());
      await tester.tap(cell('12월 9일'));
      await tester.pumpAndSettle();
      expect(find.text('불려 나갔어요'), findsNothing);
      expect(find.text('불려 나간 시간은 그날 여기에'), findsOneWidget);
    });
  });

  testWidgets('the brush has the month right under the bar', (tester) async {
    final duty = await _open();
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(393, 956),
      moves: true,
      settles: false,
    );
    await tester.pump(const Duration(seconds: 1));
    duty.space.startPainting();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Not with the card halfway under it, where the blur takes the top of what
    // it says, nor with the blur on the month itself.
    expect(duty.space.isCardAway.value, isTrue);
    final bar = DuitTopAppBarSliver.extentOf(
      tester.element(find.byType(NextDutyCard)),
    );
    expect(
      tester.getRect(find.byType(NextDutyCard)).bottom,
      lessThanOrEqualTo(bar + .5),
    );
    expect(
      tester.getRect(find.byIcon(Icons.brush_rounded).last).top,
      greaterThan(bar + 32),
    );
    expect(find.byType(NextDutyChip), findsOneWidget);
    // And the page comes back to where it was.
    duty.space.stopPainting();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      tester.getRect(find.byType(NextDutyCard)).top,
      greaterThanOrEqualTo(bar),
    );
    expect(find.byType(NextDutyChip), findsNothing);
  });

  testWidgets('the month stays in sight for whoever began below it', (
    tester,
  ) async {
    final duty = await _open();
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 600),
    );
    final page = Scrollable.of(tester.element(find.byType(NextDutyCard)))
        .position;
    page.jumpTo(page.maxScrollExtent);
    await tester.pumpAndSettle();
    final months = find.byType(DutyMonths, skipOffstage: false);
    final bar = DuitTopAppBarSliver.extentOf(
      tester.element(find.byType(DutyCalendarView)),
    );
    expect(tester.getRect(months).top, lessThan(bar));
    duty.space.startPainting();
    await tester.pumpAndSettle();
    duty.space.stopPainting();
    await tester.pumpAndSettle();
    expect(tester.getRect(months).top, greaterThan(bar));
  });

  testWidgets('a finger paints the days it passes over', (tester) async {
    final duty = await _open();
    await pumpDutyPage(tester, const DutyCalendarView());
    duty.space.startPainting(brush: 'N');
    await tester.pumpAndSettle();
    final from = tester.getCenter(cell('12월 14일'));
    final to = tester.getCenter(cell('12월 18일'));
    await tester.timedDragFrom(
      from,
      to - from,
      const Duration(milliseconds: 100),
    );
    await tester.pumpAndSettle();
    expect(
      [for (var d = 13; d <= 19; d++) duty.dutyOn('2026-12-$d')],
      [null, 'N', 'N', 'N', 'N', 'N', null],
    );
    // A touch that goes nowhere is one day.
    await tester.tapAt(tester.getCenter(cell('12월 23일')));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-12-23'), 'N');
    expect(find.byType(DutyDaySheet), findsNothing);
    // Neither do the days of the month before belong to it.
    await tester.tapAt(
      tester.getTopLeft(find.byType(DutyMonthGrid)) + const Offset(20, 30),
    );
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-29'), isNull);
    duty.space
      ..undo()
      ..undo();
    expect(duty.store.roster.value.days, isEmpty);
  });

  testWidgets('asks somebody new where their roster is', (tester) async {
    final duty = await _open(ids: 'D E');
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.text('근무표가 어디에 있나요?'), findsOneWidget);
    expect(find.text('쓰던 달력 앱'), findsOneWidget);
    expect(find.text('1월 희망 오프'), findsNothing);
    await tapDown(tester, find.text('아직 없음'));
    expect(duty.space.isPainting.value, isTrue);
    duty.space.stopPainting();
    duty.fill('2026-12-03', 'N');
    await tester.pumpAndSettle();
    expect(find.text('근무표가 어디에 있나요?'), findsNothing);
  });

  testWidgets('a month without duties offers to fill it', (tester) async {
    final duty = await _open(first: '2026-11-01', ids: 'D D E');
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.text('12월 근무표 없음'), findsOneWidget);
    // It has begun: nobody asks for days off in it any more, and it may be in
    // another calendar.
    expect(find.text('희망 오프'), findsNothing);
    expect(find.text('캡처로 옮겨오기'), findsOneWidget);
    await tapDown(tester, find.text('칠해서 채우기'));
    expect(duty.space.isPainting.value, isTrue);
    expect(find.text('12월 근무표 없음'), findsNothing);
  });

  testWidgets('days off are asked for before the next month is out', (
    tester,
  ) async {
    final duty = await _open(ids: _december);
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.text('1월 근무표'), findsOneWidget);
    expect(find.text('입력 전'), findsOneWidget);
    await tapDown(tester, find.text('쉬고 싶은 날 고르기'));
    expect(find.byType(WishSheet), findsOneWidget);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();

    duty.store
      ..setWishedOff(dutyDate('2027-01-09'), true)
      ..setWishDeadline(dutyDate('2027-01-01'), dutyDate('2026-12-20'));
    await tester.pumpAndSettle();
    expect(find.text('D-12'), findsOneWidget);
    expect(findText('병동 신청 마감 · 12월 20일 (일)'), findsOneWidget);
    expect(find.text('1/9 토'), findsOneWidget);
  });

  testWidgets('a month that is out is held against the days asked for', (
    tester,
  ) async {
    final duty = await _open(ids: _december);
    duty.store
      ..setWishedOff(dutyDate('2027-01-02'), true)
      ..setWishedOff(dutyDate('2027-01-03'), true);
    duty.fill('2027-01-01', 'E D O');
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.text('1월 근무표'), findsOneWidget);
    expect(find.text('31일 중 3일 입력'), findsOneWidget);
    expect(findText('희망 오프 2일 중 1일 반영'), findsOneWidget);
    expect(findText('1/2 데이'), findsNWidgets(2));
    expect(findText('쉬는 시간이 짧은 근무 1번'), findsOneWidget);
    expect(find.text('희망 오프'), findsNothing);
    await tapDown(tester, find.text('이어서 채우기'));
    expect(duty.calendar.currentDate.month, 1);
    expect(duty.space.isPainting.value, isTrue);
  });

  testWidgets('days are still asked for beside a training known early', (
    tester,
  ) async {
    final duty = await _open(ids: _december);
    duty.store.setDuties({
      dutyDate('2027-01-14'): 'T',
      dutyDate('2027-01-15'): 'T',
    });
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.text('31일 중 2일 입력'), findsOneWidget);
    await tapDown(tester, find.text('희망 오프'));
    expect(find.byType(WishSheet), findsOneWidget);
    expect(find.text('1월 희망 오프'), findsOneWidget);
  });

  testWidgets('the next month is told of beside any other', (tester) async {
    final duty = await _open(ids: _december);
    await pumpDutyPage(tester, const DutyCalendarView());
    duty.calendar.showDay(dutyDate('2026-11-10'));
    await tester.pumpAndSettle();
    expect(find.text('11월 근무표 없음'), findsOneWidget);
    expect(find.text('1월 근무표'), findsOneWidget);

    // There it is the month on screen that is still to be filled.
    duty.calendar.showDay(dutyDate('2027-01-10'));
    await tester.pumpAndSettle();
    expect(find.text('1월 근무표 없음'), findsOneWidget);
    expect(find.text('1월 근무표'), findsNothing);

    duty.fill('2027-01-01', List.filled(31, 'D').join(' '));
    await tester.pumpAndSettle();
    expect(find.text('다음 달 준비 끝'), findsOneWidget);
    expect(find.text('1월 보기'), findsNothing);
    duty.calendar.showDay(dutyDate('2026-12-10'));
    await tester.pumpAndSettle();
    await tapDown(tester, find.text('1월 보기'));
    expect(duty.calendar.currentDate.month, 1);
  });

  testWidgets('a month that has begun empty is asked for from any other', (
    tester,
  ) async {
    final duty = await _open(ids: _december, now: '2027-01-01 12:00');
    await pumpDutyPage(tester, const DutyCalendarView());
    duty.calendar.showDay(dutyDate('2026-12-10'));
    await tester.pumpAndSettle();
    expect(find.text('1월 근무표 없음'), findsOneWidget);
    // One after the other.
    expect(find.text('2월 근무표'), findsNothing);
    await tapDown(tester, find.text('칠해서 채우기'));
    expect(duty.calendar.currentDate.month, 1);
    expect(duty.space.isPainting.value, isTrue);
  });

  testWidgets('the bar on top takes over from the card', (tester) async {
    final duty = await _open(now: '2026-12-08 05:20', ids: _december);
    duty.store.saveTiming(
      commuteMinutes: 40,
      prepareMinutes: 60,
      earlyMinutes: 10,
    );
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 600),
    );
    expect(find.byType(NextDutyChip), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(duty.space.isCardAway.value, isTrue);
    // Out at ten past six for seven o'clock.
    expect(find.text('출발 50분'), findsOneWidget);
    expect(find.bySemanticsLabel('데이, 출발까지 50분, 맨 위로'), findsOneWidget);
    await tester.tap(find.byType(NextDutyChip));
    await tester.pumpAndSettle();
    expect(duty.space.isCardAway.value, isFalse);
  });

  testWidgets('opens the day a home-screen widget asked for', (tester) async {
    final duty = await _open(ids: _december);
    // Before the page is up, and again over a day that is open.
    duty.space.requestedDay.value = dutyDate('2026-12-24');
    await pumpDutyPage(tester, const DutyCalendarView());
    expect(find.text('12월 24일 (목)'), findsOneWidget);
    duty.space.requestedDay.value = dutyDate('2026-12-28');
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    expect(find.text('12월 28일 (월)'), findsOneWidget);
    expect(duty.space.openedDay.value, dutyDate('2026-12-28'));
    // The link itself closes whatever is open first.
    Get.until((route) => route.isFirst);
    duty.space.requestedDay.value = dutyDate('2026-12-22');
    await tester.pumpAndSettle();
    expect(find.byType(DutyCalendarView), findsOneWidget);
    expect(find.text('12월 22일 (화)'), findsOneWidget);
    expect(duty.space.openedDay.value, dutyDate('2026-12-22'));
  });

  testWidgets('shows what else a day holds under its duty', (tester) async {
    final duty = await _open(ids: _december);
    duty.calendar.showAllLayers();
    duty.calendar.data = CalendarMonthData(
      jobs: [
        for (final (id, company) in ['가온병원', '나래병원', '다온병원'].indexed)
          JobPosting(
            id: id + 1,
            title: '병동 간호사',
            companyName: company,
            expiresAt: DateTime(2026, 12, id < 2 ? 18 : 22, 18),
          ),
      ],
      settled: true,
    );
    // The letters of tests are wider than any font's.
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(640, 900),
    );
    expect(find.text('마감 2'), findsOneWidget);
    expect(find.textContaining('다온병'), findsOneWidget);
    expect(cell('12월 22일.*채용 마감 병동 간호사'), findsOneWidget);
    await tester.tap(cell('12월 22일'));
    await tester.pumpAndSettle();
    expect(findText('병동 간호사'), findsOneWidget);
  });

  testWidgets('keeps a crowded day within its column in large text', (
    tester,
  ) async {
    const standby = DutyType(
      id: 'c1',
      letter: '콜',
      name: '콜 대기',
      kind: DutyKind.call,
      startMinute: 18 * 60,
      endMinute: 8 * 60,
    );
    final duty = await _open(ids: _december, types: const [standby]);
    // A deadline's flag, the call and the number of others in one narrow name.
    duty.store
      ..setDuties({dutyDate('2026-12-20'): 'c1'})
      ..setCallOuts(dutyDate('2026-12-20'), [(start: 1290, end: 1510)]);
    duty.calendar.data = CalendarMonthData(
      jobs: [
        for (var id = 1; id <= 24; id++)
          JobPosting(
            id: id,
            title: '병동 간호사',
            companyName: '가온병원',
            // Half of them close on the day, the others went up on it.
            postedAt: DateTime(2026, 12, id.isEven ? 1 : 20, 12),
            expiresAt: DateTime(2026, 12, id.isEven ? 20 : 27, 18),
          ),
      ],
      settled: true,
    );
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(320, 700),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(cell('12월 20일 \\(일\\), 콜 대기, 불려 나감 1번'), findsOneWidget);
  });

  testWidgets('stacks the card where the text is large', (tester) async {
    final duty = await _open(now: '2026-12-08 05:20', ids: _december);
    duty.store.saveCardFolded(true);
    await pumpDutyPage(tester, const DutyCalendarView());
    final title = find.text('오늘 데이');
    final count = find.text('시작까지');
    expect(
      tester.getTopLeft(count).dx,
      greaterThan(tester.getRect(title).right),
    );
    await pumpDutyPage(tester, const DutyCalendarView(), textScale: 2);
    expect(
      tester.getTopLeft(count).dy,
      greaterThan(tester.getRect(title).bottom),
    );
    expect(tester.getTopLeft(count).dx, tester.getTopLeft(title).dx);
  });

  for (final (name, size, scale, dark) in [
    ('a small phone', const Size(320, 568), 1.0, false),
    ('large text', const Size(360, 780), 2.0, false),
    ('the largest text in the dark', const Size(390, 844), 3.1, true),
    ('a tablet', const Size(1000, 700), 1.0, true),
  ]) {
    testWidgets('fits $name', (tester) async {
      final duty = await _open(ids: _december);
      duty.store
        ..saveCardFolded(false)
        ..saveTiming(commuteMinutes: 40, prepareMinutes: 60, earlyMinutes: 10);
      await pumpDutyPage(
        tester,
        const DutyCalendarView(),
        size: size,
        textScale: scale,
        isDark: dark,
      );
      expect(tester.takeException(), isNull);
      duty.store.saveCardFolded(true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      duty.space.requestedDay.value = dutyDate('2026-12-30');
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the whole month fits a small screen with the card folded', (
    tester,
  ) async {
    await _open(ids: _december);
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(360, 780),
    );
    // The bar at the bottom takes the last 84.
    expect(
      tester.getRect(find.byType(DutyMonths)).bottom,
      lessThanOrEqualTo(780 - 84),
    );
  });
}
