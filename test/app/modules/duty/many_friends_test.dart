import 'dart:async';

import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

/// Somebody with friends by the hundred, and a dozen groups of them.
void main() {
  final names = [for (var i = 1; i <= 100; i++) '친구${'$i'.padLeft(3, '0')}'];

  /// [groups] of ten each, one after the other.
  Future<FriendSpace> open({int groups = 0}) => FriendSpace.open(
    names: names,
    before: (space) {
      for (var i = 0; i < groups; i++) {
        space.server.answer(
          space.me.id,
          'POST',
          '/v1/friend-groups',
          body: {
            'name': '모임$i',
            'friendIds': [
              for (final name in names.skip(i * 10).take(10))
                space.numbers[name],
            ],
          },
        );
      }
    },
  );

  Future<void> show(
    WidgetTester tester,
    Future<void> Function(BuildContext context) sheet,
  ) async {
    await pumpFriends(tester, size: const Size(390, 844));
    unawaited(sheet(tester.element(find.byType(DutyFriendsView))));
    await tester.pumpAndSettle();
  }

  Finder inSheet(Finder it) =>
      find.descendant(of: find.byType(ConditionSheet).last, matching: it);

  Future<void> look(WidgetTester tester, String words) async {
    await tester.enterText(find.byType(TextField).last, words);
    await tester.pumpAndSettle();
  }

  testWidgets('one to lay beside me is looked for', (tester) async {
    final space = await open(groups: 1);
    space.service.layBeside(space.numbers['친구077']);
    await show(tester, BesideMeSheet.show);
    // Only those in sight are built, whoever is there now among the first.
    final rows = tester.widgetList<FriendRow>(inSheet(find.byType(FriendRow)));
    expect(rows.length, lessThan(30));
    expect(rows.first.name, '내 근무만 보기');
    expect(rows.elementAt(1).name, '친구077');

    await look(tester, '모임0');
    expect(inSheet(find.text('친구010')), findsOneWidget);
    expect(inSheet(find.text('친구011')), findsNothing);
    await look(tester, '없는 이름');
    expect(findText('‘없는 이름’ 친구를 못 찾았어요'), findsOneWidget);

    await look(tester, '친구088');
    await tester.tap(inSheet(find.widgetWithText(FriendRow, '친구088')));
    await tester.pumpAndSettle();
    expect(friendBesideMe()?.name, '친구088');
    await closeFriends(tester);
  });

  testWidgets('a whole group is asked at once', (tester) async {
    final space = await open(groups: 2);
    await show(
      tester,
      (context) => MeetupSheet.show(context, dutyDate('2026-12-13')),
    );
    expect(
      tester.widgetList(inSheet(find.byType(FriendRow))).length,
      lessThan(30),
    );
    await look(tester, '모임1');
    await tester.tap(inSheet(find.text('모두 고르기')));
    await tester.pumpAndSettle();
    expect(find.text('10명에게 물어보기'), findsOneWidget);
    // They stay picked while others are looked for.
    await look(tester, '친구001');
    expect(inSheet(find.text('모두 고르기')), findsNothing);
    await tester.tap(inSheet(find.widgetWithText(FriendRow, '친구001')));
    await tester.pumpAndSettle();
    expect(find.text('11명에게 물어보기'), findsOneWidget);

    await look(tester, '모임1');
    await tester.tap(inSheet(find.text('모두 빼기')));
    await tester.pumpAndSettle();
    expect(find.text('1명에게 물어보기'), findsOneWidget);
    expect(space.line.told, isEmpty);
    await closeFriends(tester);
  });

  testWidgets('no more are asked than the server takes', (tester) async {
    await FriendSpace.open(
      names: [...names, for (var i = 1; i <= 5; i++) '하나$i'],
    );
    await show(
      tester,
      (context) => MeetupSheet.show(context, dutyDate('2026-12-13')),
    );
    await tester.tap(inSheet(find.text('모두 고르기')));
    await tester.pump();
    expect(find.text('100명에게 물어보기'), findsOneWidget);
    expect(findText('한 번에 100명까지 물어볼 수 있어요'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('everybody found in the list is picked at once', (tester) async {
    final space = await open(groups: 1);
    await show(tester, (_) => FriendListView.open(picks: true));
    expect(find.text('여러 명 고르기'), findsOneWidget);
    await tester.tap(find.text('모두 고르기'));
    await tester.pumpAndSettle();
    expect(find.text('100명 선택'), findsOneWidget);
    await look(tester, '모임0');
    await tester.tap(find.text('모두 빼기'));
    await tester.pumpAndSettle();
    expect(find.text('90명 선택'), findsOneWidget);
    expect(space.line.told, isEmpty);
    await closeFriends(tester);
  });

  testWidgets('groups who see my roster do not fill the tab', (tester) async {
    await open(groups: 9);
    await pumpFriends(tester);
    Finder viewers(String name) => find.textContaining('$name ·');
    expect(viewers('모임3'), findsOneWidget);
    expect(viewers('모임4'), findsNothing);
    await tester.ensureVisible(find.text('그룹 5개 더 보기'));
    await tester.tap(find.text('그룹 5개 더 보기'));
    await tester.pumpAndSettle();
    expect(viewers('모임8'), findsOneWidget);
    expect(find.textContaining('개 더 보기'), findsNothing);
    await closeFriends(tester);
  });
}
