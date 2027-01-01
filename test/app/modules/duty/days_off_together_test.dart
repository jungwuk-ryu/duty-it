import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/day_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/days_off_together.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  const names = ['김서연', '박지우', '이하늘'];

  Finder within(Finder what) =>
      find.descendant(of: find.byType(DaysOffTogether), matching: what);

  /// What a screen reader says of each day.
  List<String> days(WidgetTester tester) => [
    for (final row in within(find.byType(DayRow)).evaluate())
      tester.getSemantics(find.byWidget(row.widget)).label,
  ];

  Future<void> show(
    WidgetTester tester,
    FriendSpace space, {
    bool isSetUp = true,
    double textScale = 1,
  }) async {
    if (isSetUp) space.duty.store.setup.value = const DutySetup(isOver: true);
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 2400),
      textScale: textScale,
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('tells of the next two days off with friends', (tester) async {
    final space = await FriendSpace.open(
      names: names,
      ids: 'E O D O O O D D D O O O E E',
    );
    await show(tester, space);
    expect(within(find.text('함께 쉬는 날')), findsOneWidget);
    expect(days(tester), [
      '12월 9일 (수), 오프, 김서연 종일, 이하늘 14:00부터',
      '12월 12일 (토), 쓰옾 3일 중 2일차, 박지우 종일, 김서연 15:40부터, 이하늘 15:40부터',
    ]);
    expect(within(findText('이 밖에 종일 4일, 몇 시간 7일 더 볼 수 있어요.')), findsOneWidget);

    await tester.tap(within(find.byType(DayRow)).first);
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
    expect(find.text('12월 9일 (수)'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('stays whichever month is looked at', (tester) async {
    final space = await FriendSpace.open(names: names);
    await show(tester, space);
    final before = days(tester);
    expect(before, isNotEmpty);
    await tester.tap(find.bySemanticsLabel('이전 달').first);
    await tester.pumpAndSettle();
    expect(Get.find<CalendarViewController>().currentDate.month, 11);
    expect(days(tester), before);
    await closeFriends(tester);
  });

  testWidgets('names three of many, those with the whole day first', (
    tester,
  ) async {
    final space = await FriendSpace.open(
      names: [for (var i = 1; i <= 14; i++) '친구$i'],
      ids: 'E O D',
    );
    await show(tester, space);
    expect(days(tester).single, matches(r'^12월 9일 \(수\), 오프(, 친구\d+ 종일){3}'));
    expect(days(tester).single, endsWith('종일 쉬는 친구 2명 더'));
    await closeFriends(tester);
  });

  testWidgets('calls a holiday by its name', (tester) async {
    final space = await FriendSpace.open(
      names: const ['김서연'],
      now: '2026-12-23 12:00',
      before: (space) =>
          space.people['김서연']!.works('2026-12-23', 'D O O D D D D D O'),
    );
    space.duty.fill('2026-12-23', 'D O O D D D D D O');
    await show(tester, space);
    expect(days(tester), [
      '12월 24일 (목), 크리스마스 이브, 김서연 종일',
      startsWith('12월 25일 (금), '),
    ]);
    expect(days(tester).last, isNot(contains('오프')));
    // The last day of the year, and the evenings after the same duties.
    expect(within(findText('이 밖에 종일 1일, 몇 시간 6일 더 볼 수 있어요.')), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('says so where there is no such day', (tester) async {
    final space = await FriendSpace.open(names: names, ids: 'E E D D D D');
    await show(tester, space);
    expect(within(find.byType(DayRow)), findsNothing);
    expect(
      within(findTextContaining('2주 안에 종일 같이 쉬는 날이 아직 없어요.')),
      findsOneWidget,
    );
    await closeFriends(tester);
  });

  testWidgets('does not speak for friends whose duties are not known', (
    tester,
  ) async {
    final space = await FriendSpace.open(
      names: const [],
      before: (space) => space.server.connect(space.me, space.meet('정하늘')),
    );
    await show(tester, space);
    expect(within(findText('아직 보이는 친구 근무가 없어요.')), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('asks for my own duties where there are none to come', (
    tester,
  ) async {
    final space = await FriendSpace.open(now: '2026-12-28 12:00');
    await show(tester, space);
    expect(within(find.text('내 근무표 넣기')), findsOneWidget);
    expect(within(find.text('2주 겹쳐보기')), findsNothing);

    // The month on screen asks for them itself.
    space.duty.calendar.showDay(dutyDate('2027-01-10'));
    await tester.pumpAndSettle();
    expect(find.text('1월 근무표가 아직 없어요'), findsOneWidget);
    expect(within(find.byType(Text)), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('leads to the first friend once the rest is set up', (
    tester,
  ) async {
    final space = await FriendSpace.open(names: const []);
    await show(tester, space, isSetUp: false);
    expect(within(find.byType(Text)), findsNothing);

    space.duty.store.setup.value = const DutySetup(isOver: true);
    await tester.pumpAndSettle();
    await tester.tap(within(find.text('친구 추가')));
    await tester.pumpAndSettle();
    expect(find.byType(AddFriendSheet), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('fits large text', (tester) async {
    final space = await FriendSpace.open(
      names: const ['김서연', '아주긴이름을가진친구입니다', '이하늘'],
      ids: 'E O D O O O D D D O O O E E',
    );
    await show(tester, space, textScale: 2);
    expect(within(find.byType(DayRow)), findsNWidgets(2));
    await closeFriends(tester);
  });
}
