import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_layers_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_calendar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';

const _landscape = Size(1180, 820);
const _portrait = Size(820, 1180);
const _month = 'D D E O O N N O O D D E E O O D D N N O O E E D O O D D E O N';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Finder day(int of) => find.bySemanticsLabel(RegExp('^12월 $of일'));

  Future<DutySpaceFixture> open() async {
    final duty = await DutySpaceFixture.open(ids: _month);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    return duty;
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = _landscape,
    double textScale = 1,
  }) => pumpDutyPage(
    tester,
    const DutyCalendarView(),
    size: size,
    textScale: textScale,
  );

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    closeDutySpace();
  }

  DutyMonthGrid grid(WidgetTester tester) =>
      tester.widget<DutyMonthGrid>(find.byType(DutyMonthGrid).first);

  group('in landscape', () {
    testWidgets('has the whole month beside everything else', (tester) async {
      final duty = await open();
      duty.decorBook.setDDay(DDay(date: dutyDate('2026-12-25'), name: '성탄절'));
      await pump(tester);
      final calendar = tester.getRect(find.byType(DutyCalendar));
      expect(calendar.right, lessThanOrEqualTo(1180 - 402));
      expect(calendar.bottom, lessThanOrEqualTo(820));
      for (final day in [day(1), day(31)]) {
        expect(calendar.contains(tester.getRect(day).bottomRight), isTrue);
      }
      for (final aside in [NextDutyCard, DDayCard, NextMonthCard]) {
        expect(find.byType(aside), findsOneWidget, reason: '$aside');
        expect(
          tester.getRect(find.byType(aside)).left,
          greaterThanOrEqualTo(calendar.right),
          reason: '$aside',
        );
      }
      // The card has its place, so nothing is there to fold it.
      expect(
        tester.widget<NextDutyCard>(find.byType(NextDutyCard)).onFold,
        isNull,
      );
      await close(tester);
    });

    testWidgets('opens a day beside the calendar, and turns it there', (
      tester,
    ) async {
      final duty = await open();
      await pump(tester);
      await tester.tap(day(10));
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(DutyDaySheet));
      final calendar = tester.getRect(find.byType(DutyCalendar));
      expect(sheet.left, greaterThanOrEqualTo(calendar.right));
      expect(find.text('12월 10일 (목)'), findsOneWidget);
      expect(grid(tester).selectedDay, dutyDate('2026-12-10'));

      // The same one turns to the next day that is touched.
      await tester.tap(day(21));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(find.text('12월 21일 (월)'), findsOneWidget);
      expect(grid(tester).selectedDay, dutyDate('2026-12-21'));

      // Closed, the next touch opens one again.
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsNothing);
      expect(duty.space.openedDay.value, isNull);
      await tester.tap(day(3));
      await tester.pumpAndSettle();
      expect(find.text('12월 3일 (목)'), findsOneWidget);
      await close(tester);
    });

    testWidgets('closes the day when something else begins', (tester) async {
      final duty = await open();
      await pump(tester);
      for (final (begin, end) in [
        (duty.space.startPainting, duty.space.stopPainting),
        (duty.decor.start, duty.decor.stop),
      ]) {
        await tester.tap(day(10));
        await tester.pumpAndSettle();
        expect(find.byType(DutyDaySheet), findsOneWidget);
        begin();
        await tester.pumpAndSettle();
        expect(find.byType(DutyDaySheet), findsNothing);
        end();
        await tester.pumpAndSettle();
      }
      await close(tester);
    });

    testWidgets('can be scrolled where it does not fit', (tester) async {
      await open();
      await pump(tester, size: const Size(1100, 620), textScale: 1.6);
      expect(tester.takeException(), isNull);
      final calendar = find.descendant(
        of: find.byType(DutyCalendarView),
        matching: find.byType(DutyCalendar),
      );
      expect(tester.getRect(calendar).bottom, greaterThan(620));
      final card = tester.getRect(find.byType(NextDutyCard));
      await tester.dragFrom(const Offset(400, 400), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.getRect(calendar).bottom, lessThanOrEqualTo(620));
      // What stands beside it stays where it is.
      expect(tester.getRect(find.byType(NextDutyCard)), card);
      await close(tester);
    });
  });

  group('in portrait', () {
    testWidgets('has the duty beside the count, and the cards in columns', (
      tester,
    ) async {
      final duty = await open();
      duty.decorBook.setDDay(DDay(date: dutyDate('2026-12-25'), name: '성탄절'));
      await pump(tester, size: _portrait);
      final card = tester.getRect(find.byType(NextDutyCard));
      final count = tester.getRect(find.byType(DDayCard));
      final calendar = tester.getRect(find.byType(DutyCalendar));
      expect(count.left, greaterThan(card.right));
      expect(count.height, card.height);
      expect(calendar.top, greaterThanOrEqualTo(card.bottom));
      // All of the month is in sight at once.
      expect(calendar.bottom, lessThanOrEqualTo(1180));
      expect(calendar.width, greaterThan(700));
      await close(tester);
    });

    testWidgets('gives a day a card over the calendar', (tester) async {
      await open();
      await pump(tester, size: _portrait);
      await tester.tap(day(10));
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(DutyDaySheet));
      expect(sheet.center.dx, closeTo(410, 1));
      expect(sheet.width, 514);
      // The page waits for it.
      await tester.tapAt(const Offset(20, 600));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsNothing);
      await close(tester);
    });

    testWidgets('folds the card only where the window is low', (tester) async {
      final duty = await open();
      duty.store.saveCardFolded(true);
      await pump(tester, size: const Size(673, 841));
      expect(
        tester.widget<NextDutyCard>(find.byType(NextDutyCard)).folded,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await pump(tester, size: _portrait);
      expect(
        tester.widget<NextDutyCard>(find.byType(NextDutyCard)).folded,
        isFalse,
      );
      await close(tester);
    });
  });

  group('the weeks', () {
    testWidgets('share the height, and have names for it', (tester) async {
      final duty = await open();
      duty.calendar.data = CalendarMonthData(
        deviceEvents: [
          for (final title in ['치과', '은행', '택배', '산책'])
            phoneEvent(title, DateTime(2026, 12, 9)),
        ],
        settled: true,
      );
      await pump(tester, size: const Size(1366, 1024));
      final high = grid(tester).metrics;
      expect(find.text('치과'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, size: const Size(1133, 744));
      final low = grid(tester).metrics;
      expect(low.weekHeight, lessThan(high.weekHeight));
      expect(low.lines, lessThan(high.lines));
      expect(low.capsuleHeight, lessThan(high.capsuleHeight));
      await close(tester);
    });

    testWidgets('never get in the way of themselves', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (inner) {
            context = inner;
            return const SizedBox();
          },
        ),
      );
      var before = DutyGridMetrics.wide(context, week: 50);
      for (var week = 51.0; week < 160; week++) {
        final now = DutyGridMetrics.wide(context, week: week);
        final foot = now.capsuleTop + now.capsuleHeight;
        expect(now.marksTop, greaterThan(foot), reason: '$week');
        expect(
          now.marksTop + (now.lines - 1) * now.markStep + now.markHeight,
          lessThanOrEqualTo(week),
          reason: '$week',
        );
        // Nothing gets smaller where there is more room.
        expect(now.capsuleTop, greaterThanOrEqualTo(before.capsuleTop));
        expect(now.capsuleHeight, greaterThanOrEqualTo(before.capsuleHeight));
        expect(now.lines, greaterThanOrEqualTo(before.lines));
        before = now;
      }
    });
  });

  group('with a friend', () {
    testWidgets('has their faces in the bar', (tester) async {
      final space = await FriendSpace.open(now: '2026-12-10 20:00');
      await pump(tester);
      expect(find.byType(BesideMeButton), findsNothing);
      expect(find.byType(BesideMeFaces), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('김서연님 근무 겹쳐보기'));
      await tester.pumpAndSettle();
      expect(space.service.beside?.id, space.numbers['김서연']);
      expect(grid(tester).beside!.name, '김서연');
      // The same tap takes them away.
      await tester.tap(find.bySemanticsLabel('김서연님 근무 겹쳐보기'));
      await tester.pumpAndSettle();
      expect(space.service.beside, isNull);
      await closeFriends(tester);
    });

    testWidgets('tells from when both are free, and keeps the names', (
      tester,
    ) async {
      final space = await FriendSpace.open(now: '2026-12-08 12:00');
      space.duty.calendar.data = CalendarMonthData(
        deviceEvents: [phoneEvent('치과', DateTime(2026, 12, 9))],
        settled: true,
      );
      space.service.layBeside(space.numbers['김서연']);
      await pump(tester, size: const Size(1366, 1024));
      expect(find.text('치과'), findsWidgets);
      final beside = grid(tester).beside!;
      expect(beside.freeOn, isNotEmpty);
      expect(
        beside.freeOn.keys.every(
          (day) => !day.isBefore(dutyDate('2026-12-08')),
        ),
        isTrue,
      );
      expect(find.byType(MeetChip), findsAtLeast(beside.freeOn.length));
      expect(find.text('같이 비는 시간'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('has items beside the dates', (tester) async {
    final duty = await open();
    // The last day of a week has the least room.
    for (final on in ['2026-12-10', '2026-12-26']) {
      duty.decorBook.putItem(dutyDate(on), 'kong');
    }
    for (final size in const [_landscape, _portrait, Size(673, 841)]) {
      await pump(tester, size: size);
      final items = find.descendant(
        of: find.byType(DecorLayer),
        matching: find.byType(ItemPicture),
      );
      expect(items, findsNWidgets(2));
      for (final (index, on) in [10, 26].indexed) {
        final cell = tester.getRect(day(on));
        final item = tester.getRect(items.at(index));
        final date = tester.getRect(
          find.descendant(
            of: find.byType(DutyMonthGrid),
            matching: find.text('$on'),
          ),
        );
        // The letters of a test are a little wider than real ones.
        expect(item.left, greaterThan(date.right - 2), reason: '$size');
        expect(item.right, lessThanOrEqualTo(cell.right), reason: '$size');
        expect(date.right, lessThan(cell.center.dx), reason: '$size');
      }
      await tester.pumpWidget(const SizedBox());
    }
    await close(tester);
  });

  testWidgets('keeps the weeks of a decorated month legible in a low window', (
    tester,
  ) async {
    // Six weeks, with two notes and a scene, on a phone that is unfolded.
    final duty = await DutySpaceFixture.open(
      now: '2027-01-02 12:00',
      first: '2027-01-01',
      ids: _month,
    );
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    duty.decorBook
      ..setPaper(PixelScene.snow)
      ..setTitle(DateTime(2027), const MonthTitle('새해'));
    for (final day in ['2027-01-07', '2027-01-20']) {
      duty.decorBook.putTape(
        dutyDate(day),
        const DecorTape(patternCode: 'stripe', days: 2, text: '메모'),
      );
    }
    for (final size in const [Size(951, 669), Size(700, 620), _landscape]) {
      await pump(tester, size: size);
      final metrics = grid(tester).metrics;
      expect(metrics.weekHeight, greaterThanOrEqualTo(52), reason: '$size');
      // What is under the weeks is not pushed out of the paper either.
      final calendar = tester.getRect(find.byType(DutyCalendar));
      expect(
        tester.getRect(find.byType(DutyMonthGrid).first).bottom,
        lessThan(calendar.bottom - 100),
        reason: '$size',
      );
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
    }
    await close(tester);
  });

  testWidgets('asks for no number of names where the days say it', (
    tester,
  ) async {
    await open();
    await pump(tester);
    await tester.tap(find.textContaining('내 일정').first);
    await tester.pumpAndSettle();
    expect(find.byType(CalendarLayersSheet), findsOneWidget);
    expect(find.text('일정 이름'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, size: const Size(390, 844));
    await tapDown(tester, find.textContaining('내 일정').first);
    await tester.pumpAndSettle();
    expect(find.text('일정 이름'), findsOneWidget);
    await close(tester);
  });
}
