import 'dart:async';

import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_on_day.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';

void main() {
  /// What a screen reader says of each friend.
  List<String> friends(WidgetTester tester) => [
    for (final row
        in find
            .descendant(
              of: find.byType(FriendsOnDay),
              matching: find.byType(FriendRow),
            )
            .evaluate())
      tester.getSemantics(find.byWidget(row.widget)).label,
  ];

  Future<void> show(
    WidgetTester tester,
    String day, {
    double textScale = 1,
  }) async {
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 1600),
      textScale: textScale,
    );
    unawaited(
      DutyDaySheet.show(
        tester.element(find.byType(DutyCalendarView)),
        dutyDate(day),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('says what friends do and when they have time', (tester) async {
    await FriendSpace.open(names: const ['김서연', '박지우', '이하늘']);
    await show(tester, '2026-12-13');
    expect(friends(tester), [
      '김서연, 쉬는 날, 종일 같이 쉬어요',
      '박지우, 쉬는 날, 종일 같이 쉬어요',
      '이하늘, 쉬는 날, 종일 같이 쉬어요',
    ]);

    await tester.tap(find.byTooltip('다음 날'));
    await tester.pumpAndSettle();
    // Whoever has the whole day comes first.
    expect(friends(tester).first, '이하늘, 쉬는 날, 종일 같이 쉬어요');
    expect(friends(tester), contains('김서연, 데이 · 07:00–15:00, 15:40부터 같이 비어요'));
    await tester.tap(find.byType(FriendRow).first);
    await tester.pumpAndSettle();
    expect(find.byType(FriendSheet), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('begins with the one laid over mine', (tester) async {
    final space = await FriendSpace.open(names: const ['김서연', '박지우']);
    await show(tester, '2026-12-09');
    expect(friends(tester).first, startsWith('김서연, '));
    space.service.layBeside(space.numbers['박지우']);
    await tester.pumpAndSettle();
    expect(friends(tester).first, startsWith('박지우, '));
    await closeFriends(tester);
  });

  testWidgets('leaves others out of a day gone by', (tester) async {
    final space = await FriendSpace.open(now: '2026-12-15 12:00');
    await show(tester, '2026-12-13');
    expect(friends(tester), isEmpty);
    space.service.layBeside(space.numbers['김서연']);
    await tester.pumpAndSettle();
    expect(friends(tester), ['김서연, 쉬는 날']);
    await closeFriends(tester);
  });

  testWidgets('names three of many and leads to the rest', (tester) async {
    await FriendSpace.open(names: [for (var i = 1; i <= 9; i++) '친구$i']);
    await show(tester, '2026-12-13', textScale: 2);
    expect(friends(tester), hasLength(3));
    await tester.tap(find.text('이날 볼 수 있는 친구 9명 모두 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(MeetupSheet), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('has nothing to say of a day nobody has duties on', (
    tester,
  ) async {
    await FriendSpace.open();
    await show(tester, '2026-12-28');
    expect(friends(tester), isEmpty);
    expect(find.text('친구'), findsNothing);
    await closeFriends(tester);
  });
}
