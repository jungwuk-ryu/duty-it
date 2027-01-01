import 'dart:async';

import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/records/rest_together_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  Finder within(Finder what) =>
      find.descendant(of: find.byType(RestTogetherSection), matching: what);

  Finder spoken(String text) => within(find.bySemanticsLabel(RegExp(text)));

  Future<void> show(
    WidgetTester tester,
    FriendSpace space, {
    double textScale = 1,
  }) async {
    space.duty.space.isYearly.value = true;
    await pumpDutyPage(
      tester,
      const DutyRecordsView(),
      size: const Size(390, 4200),
      textScale: textScale,
    );
  }

  testWidgets('says with whom the days off were shared', (tester) async {
    final space = await FriendSpace.open(now: '2026-12-28 12:00');
    await show(tester, space);
    expect(tester.takeException(), isNull);
    expect(within(find.text('같이 쉰 날')), findsOneWidget);
    expect(within(findText('김서연님과 가장 많이 쉬었어요')), findsOneWidget);
    // The 9th, 13th and 20th, and the 13th and 21st: the 20th begins with the
    // sleep after a night.
    expect(spoken(r'^김서연, 같이 쉰 날 3일$'), findsOneWidget);
    expect(spoken(r'^박지우, 같이 쉰 날 2일$'), findsOneWidget);
    expect(within(findText('12월부터 오늘까지 셌어요')), findsOneWidget);
    final bars = tester.widgetList<RecordBar>(within(find.byType(RecordBar)));
    expect([for (final bar in bars) bar.share], [1, 2 / 3]);
    await closeFriends(tester);
  });

  testWidgets('counts no day that is still to come', (tester) async {
    final space = await FriendSpace.open(now: '2026-12-13 12:00');
    await show(tester, space);
    expect(spoken(r'^김서연, 같이 쉰 날 2일$'), findsOneWidget);
    expect(spoken(r'^박지우, 같이 쉰 날 1일$'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('waits for the months before this one', (tester) async {
    final space = await FriendSpace.open(
      now: '2026-12-28 12:00',
      since: {'박지우': '2026-10-01'},
      before: (space) => space.people['박지우']!.works('2026-10-05', 'O O O O'),
    );
    space.duty.fill('2026-10-05', 'O O O D');
    final answer = space.line.holdsBack = Completer();
    await show(tester, space);
    expect(within(find.text('같이 쉰 날')), findsNothing);

    answer.complete();
    space.line.holdsBack = null;
    await tester.pumpAndSettle();
    expect(within(findText('박지우님과 가장 많이 쉬었어요')), findsOneWidget);
    // They began at different times, which the numbers alone do not tell.
    expect(spoken(r'^박지우, 10월부터, 같이 쉰 날 5일$'), findsOneWidget);
    expect(spoken(r'^김서연, 12월부터, 같이 쉰 날 3일$'), findsOneWidget);
    expect(within(findText('친구가 된 달부터 오늘까지 셌어요')), findsOneWidget);
    expect(
      space.line.asked.where((line) => line.contains('from=2026-10-01')),
      hasLength(1),
    );
    await closeFriends(tester);
  });

  testWidgets('asks again until there is an answer', (tester) async {
    final space = await FriendSpace.open(
      names: ['김서연'],
      since: {'김서연': '2026-10-01'},
      now: '2026-12-28 12:00',
      isSilent: true,
    );
    await show(tester, space);
    expect(within(find.text('같이 쉰 날')), findsNothing);

    // The friends come in after the page, but not what they did before.
    space.line
      ..trouble = 500
      ..troubledAt = 'GET /v1/friends/duties';
    await space.service.refresh();
    await tester.pumpAndSettle();
    expect(space.service.book.value.friends, hasLength(1));
    expect(within(find.text('같이 쉰 날')), findsNothing);

    space.line.trouble = null;
    await space.service.refresh();
    await tester.pumpAndSettle();
    expect(spoken(r'^김서연, 같이 쉰 날 3일$'), findsOneWidget);
    expect(within(findText('10월부터 오늘까지 셌어요')), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('comes in by itself once the line is back', (tester) async {
    final space = await FriendSpace.open(
      names: ['김서연'],
      since: {'김서연': '2026-10-01'},
      now: '2026-12-28 12:00',
    );
    space.line.trouble = 500;
    await show(tester, space);
    expect(within(find.text('같이 쉰 날')), findsNothing);

    space.line.trouble = null;
    space.duty.now = space.duty.now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(spoken(r'^김서연, 같이 쉰 날 3일$'), findsOneWidget);
    expect(within(findText('10월부터 오늘까지 셌어요')), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('is there for a year gone by as well', (tester) async {
    final space = await FriendSpace.open(
      names: ['김서연'],
      since: {'김서연': '2025-01-01'},
      before: (space) => space.people['김서연']!.works('2025-12-30', 'O O O'),
    );
    space.duty.fill('2025-12-20', 'D D D D D D D D D D O O O');
    space.duty.calendar.showMonth(DateTime(2025, 12));
    await show(tester, space);
    expect(spoken(r'^김서연, 같이 쉰 날 2일$'), findsOneWidget);
    // Nobody has to be told who a single one is.
    expect(within(find.byType(RecordHeadline)), findsNothing);
    expect(within(find.byType(RecordNote)), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('unfolds for many', (tester) async {
    final names = ['가람', '나래', '다솜', '라온', '마루', '바다', '사랑', '아름'];
    final space = await FriendSpace.open(names: names, now: '2026-12-28 12:00');
    await show(tester, space);
    expect(spoken(', 같이 쉰 날'), findsNWidgets(5));
    await tapDown(tester, within(find.text('3명 더 보기')));
    expect(spoken(', 같이 쉰 날'), findsNWidgets(8));
    expect(within(find.textContaining('더 보기')), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('leads to the friend', (tester) async {
    final space = await FriendSpace.open(now: '2026-12-28 12:00');
    await show(tester, space);
    await tapDown(tester, spoken('^박지우'));
    expect(
      tester.widget<FriendSheet>(find.byType(FriendSheet)).id,
      space.numbers['박지우'],
    );
    await closeFriends(tester);
  });

  testWidgets('is not there with nobody to count', (tester) async {
    final space = await FriendSpace.open(
      names: ['김서연'],
      now: '2026-12-28 12:00',
      before: (space) => space.server.share(space.people['김서연']!, space.me, {
        'daysOff': false,
      }),
    );
    await show(tester, space);
    expect(find.text('같이 쉰 날'), findsNothing);
    // What stands after it is still there.
    expect(find.byType(RestTogetherSection), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('has room for long names and large letters', (tester) async {
    final space = await FriendSpace.open(
      names: ['칠십이병동 김서연 선생님', '박지우'],
      since: {'칠십이병동 김서연 선생님': '2026-11-01'},
      now: '2026-12-28 12:00',
    );
    await show(tester, space, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(spoken('^칠십이병동 김서연 선생님, 11월부터'), findsOneWidget);
    await closeFriends(tester);
  });
}
