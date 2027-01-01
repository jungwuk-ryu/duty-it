import 'dart:async';

import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_layers_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Finder cell(String spoken) => find.bySemanticsLabel(RegExp('^$spoken'));

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
  }) => pumpDutyPage(
    tester,
    const DutyCalendarView(),
    size: size,
    textScale: textScale,
    isDark: isDark,
  );

  DutyBeside? shown(WidgetTester tester) =>
      tester.widget<DutyMonthGrid>(find.byType(DutyMonthGrid).first).beside;

  testWidgets('puts a friend’s days under mine, and takes them away', (
    tester,
  ) async {
    final space = await FriendSpace.open(now: '2026-12-10 20:00');
    await pump(tester);
    expect(shown(tester), isNull);
    expect(find.text('회복 오프'), findsOneWidget);

    await tester.tap(find.byType(BesideMeButton));
    await tester.pumpAndSettle();
    expect(find.text('누구 근무를 겹쳐 볼까요?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FriendRow, '김서연'));
    await tester.pumpAndSettle();
    expect(find.byType(BesideMeSheet), findsNothing);
    expect(shown(tester)!.name, '김서연');
    // Those that are over as well as those to come.
    expect(shown(tester)!.sharedOff, {
      dutyDate('2026-12-09'),
      dutyDate('2026-12-13'),
      dutyDate('2026-12-20'),
    });
    expect(cell('12월 13일 \\(일\\), 오프, 김서연님 쉬는 날, 같이 쉬는 날'), findsOneWidget);
    expect(
      cell('12월 10일 \\(목\\), 오늘, 데이 07:00부터, 김서연님 쉬는 날\$'),
      findsOneWidget,
    );
    // Before they were friends nothing is known.
    expect(cell('12월 7일 \\(월\\), 근무 없음, 김서연님 근무는 아직 몰라요'), findsOneWidget);
    expect(find.text('김서연 근무'), findsOneWidget);
    expect(find.text('같이 쉬는 날'), findsOneWidget);
    expect(find.text('회복 오프'), findsNothing);

    await tester.tap(find.bySemanticsLabel('김서연님 근무 겹쳐보기 끄기'));
    await tester.pumpAndSettle();
    expect(shown(tester), isNull);
    expect(space.service.beside, isNull);
    expect(find.text('회복 오프'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('gives way to the brush', (tester) async {
    final space = await FriendSpace.open();
    space.service.layBeside(space.numbers['박지우']);
    await pump(tester);
    expect(shown(tester)!.name, '박지우');
    space.duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(shown(tester), isNull);
    expect(find.byType(BesideMeButton), findsNothing);
    expect(find.byType(BesideMeChip), findsNothing);
    space.duty.space.stopPainting();
    await tester.pumpAndSettle();
    expect(shown(tester)!.name, '박지우');
    await closeFriends(tester);
  });

  testWidgets('leaves my own plans a dot, and their names the sheet', (
    tester,
  ) async {
    final space = await FriendSpace.open();
    space.duty.calendar.data = CalendarMonthData(
      deviceEvents: [phoneEvent('치과', DateTime(2026, 12, 9))],
      settled: true,
    );
    await pump(tester);
    expect(find.text('치과'), findsOneWidget);
    space.service.layBeside(space.numbers['김서연']);
    await tester.pumpAndSettle();
    expect(find.text('치과'), findsNothing);
    // It is still said, and there once the day is opened.
    expect(cell('12월 9일 .*내 캘린더 치과'), findsOneWidget);
    await tester.tap(cell('12월 9일').first);
    await tester.pumpAndSettle();
    expect(find.text('치과'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('says in a day what the friend does and when both are free', (
    tester,
  ) async {
    final space = await FriendSpace.open();
    await pump(tester);
    Finder row() => find.descendant(
      of: find.byType(DutyDaySheet),
      matching: find.byType(FriendRow),
    );
    Future<void> open(String day) async {
      unawaited(
        DutyDaySheet.show(
          tester.element(find.byType(DutyCalendarView)),
          dutyDate(day),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open('2026-12-13');
    expect(row(), findsNothing);
    space.service.layBeside(space.numbers['김서연']);
    await tester.pumpAndSettle();
    expect(find.text('김서연 · 쉬는 날'), findsOneWidget);
    expect(findText('종일 같이 쉬어요'), findsOneWidget);

    // They work in the morning; the evening is left.
    await tester.tap(find.byTooltip('다음 날'));
    await tester.pumpAndSettle();
    expect(find.text('김서연 · 데이 · 07:00–15:00'), findsOneWidget);
    expect(findText('15:40–21:00 같이 비어요'), findsOneWidget);
    await tester.tap(row());
    await tester.pumpAndSettle();
    expect(find.byType(FriendSheet), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('is a switch in the friend’s own sheet', (tester) async {
    final space = await FriendSpace.open();
    await pump(tester, size: const Size(390, 1500));
    unawaited(
      FriendSheet.show(
        tester.element(find.byType(DutyCalendarView)),
        space.numbers['박지우']!,
      ),
    );
    await tester.pumpAndSettle();
    final row = find.widgetWithText(SettingsToggleTile, '내 달력에 겹쳐보기');
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(space.service.beside!.name, '박지우');
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(space.service.beside, isNull);
    await closeFriends(tester);
  });

  testWidgets('offers only friends with days to show', (tester) async {
    final space = await FriendSpace.open(
      before: (space) {
        space.server
          ..share(space.people['김서연']!, space.me, {
            'duty': false,
            'daysOff': false,
          })
          ..share(space.people['박지우']!, space.me, {'duty': false});
      },
    );
    await pump(tester, size: const Size(390, 1500));
    unawaited(
      CalendarLayersSheet.show(tester.element(find.byType(DutyCalendarView))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('친구 근무 겹쳐보기'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FriendRow, '김서연'), findsNothing);
    expect(findText('쉬는 날만 보여요'), findsOneWidget);
    await tester.tap(find.widgetWithText(FriendRow, '박지우'));
    await tester.pumpAndSettle();
    expect(findText('박지우님 근무가 보여요'), findsOneWidget);

    // Nobody hears why somebody is not there any more.
    space.server.share(space.people['박지우']!, space.me, {'daysOff': false});
    await space.service.refresh();
    await tester.pumpAndSettle();
    expect(shown(tester), isNull);
    expect(find.byType(BesideMeButton), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('is not there without friends', (tester) async {
    await FriendSpace.open(names: const []);
    await pump(tester, size: const Size(390, 1500));
    expect(find.byType(BesideMeButton), findsNothing);
    unawaited(
      CalendarLayersSheet.show(tester.element(find.byType(DutyCalendarView))),
    );
    await tester.pumpAndSettle();
    expect(find.text('친구 근무 겹쳐보기'), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('asks for a month further away once it is looked at', (
    tester,
  ) async {
    final space = await FriendSpace.open(
      before: (space) => space.people['김서연']!.works('2027-03-01', 'D D N O'),
    );
    space.service.layBeside(space.numbers['김서연']);
    await pump(tester);
    space.line.asked.clear();
    space.duty.calendar.showMonth(DateTime(2027, 3));
    await tester.pumpAndSettle();
    expect(
      space.line.asked.where((line) => line.contains('2027-03-31')),
      hasLength(1),
    );
    expect(cell('3월 3일 .*김서연님 나이트'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('fits a small phone with large text, in the dark', (
    tester,
  ) async {
    final space = await FriendSpace.open(names: const ['남궁하늘빛나래', '박지우']);
    space.service.layBeside(space.numbers['남궁하늘빛나래']);
    for (final (size, textScale) in [
      (const Size(320, 640), 2.0),
      (const Size(350, 700), 1.35),
      (const Size(844, 390), 1.0),
    ]) {
      await pump(tester, size: size, textScale: textScale, isDark: true);
      expect(tester.takeException(), isNull, reason: '$size');
      unawaited(
        BesideMeSheet.show(tester.element(find.byType(DutyCalendarView))),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
    }
    await closeFriends(tester);
  });
}
