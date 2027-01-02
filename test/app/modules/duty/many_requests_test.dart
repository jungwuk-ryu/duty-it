import 'package:duty_it/app/modules/duty/widgets/friends/answer_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_many_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';
import '../../../helpers/ward_space.dart';

/// More who wait for an answer than there is room for a card each.
void main() {
  Future<FriendSpace> open(int count) => FriendSpace.open(
    before: (space) {
      for (var i = 1; i <= count; i++) {
        space.server.request(space.meet('손님$i'), space.me);
      }
    },
  );

  Finder inSheet(Finder it) =>
      find.descendant(of: find.byType(ConditionSheet).last, matching: it);

  Future<void> tap(WidgetTester tester, Finder it) async {
    await tester.ensureVisible(it);
    await tester.pumpAndSettle();
    await tester.tap(it);
    await tester.pumpAndSettle();
  }

  group('of those who would be friends', () {
    testWidgets('two have a card each', (tester) async {
      await open(2);
      await pumpFriends(tester);
      expect(find.byType(AnswerCard), findsNWidgets(2));
      await closeFriends(tester);
    });

    testWidgets('a dozen are one card, and are let in by name', (tester) async {
      final space = await open(15);
      await pumpFriends(tester);
      expect(find.byType(AnswerCard), findsNothing);
      expect(findTextContaining('친구 요청 15'), findsOneWidget);
      expect(findText('손님1님 외 14명'), findsOneWidget);

      await tap(tester, findText('손님1님 외 14명'));
      expect(find.text('친구 받기'), findsOneWidget);
      // Nobody gets to see my roster before I say who.
      await tap(tester, find.text('친구 받기'));
      expect(space.takeTold(), isEmpty);

      await tap(tester, inSheet(find.widgetWithText(FriendRow, '손님3')));
      await tap(tester, inSheet(find.widgetWithText(FriendRow, '손님7')));
      await tap(tester, find.text('2명 친구 받기'));
      expect(space.takeTold(), hasLength(2));
      expect(findText('2명과 친구가 됐어요'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['손님3']!), isTrue);
      expect(space.server.areFriends(space.me, space.people['손님1']!), isFalse);
      // The others wait on.
      expect(inSheet(find.byType(FriendRow)), findsNWidgets(13));
      expect(find.text('친구 받기'), findsOneWidget);

      await tap(tester, inSheet(find.widgetWithText(FriendRow, '손님1')));
      await tap(tester, find.text('1명 거절'));
      expect(findText('거절했어요. 손님1님에게 알림은 가지 않아요'), findsOneWidget);

      await tap(tester, inSheet(find.text('모두 고르기')));
      await tap(tester, find.text('12명 친구 받기'));
      expect(find.byType(AnswerManySheet), findsNothing);
      expect(find.byType(WaitingForMe), findsNothing);
      expect(find.text('전체 16'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('some are looked for, and one is blocked', (tester) async {
      final space = await open(13);
      await pumpFriends(tester);
      await tap(tester, findText('손님1님 외 12명'));
      await tester.enterText(find.byType(TextField).last, '손님12');
      await tester.pumpAndSettle();
      expect(inSheet(find.byType(FriendRow)), findsOneWidget);
      await tap(tester, find.byTooltip('손님12님 차단이나 신고'));
      await tap(tester, find.text('차단하기'));
      expect(space.server.hasBlocked(space.me, space.people['손님12']!), isTrue);
      expect(findText('‘손님12’님을 못 찾았어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('all are back when the line was down', (tester) async {
      final space = await open(5);
      await pumpFriends(tester);
      await tap(tester, findText('손님1님 외 4명'));
      await tap(tester, inSheet(find.text('모두 고르기')));
      space.line.trouble = 0;
      await tap(tester, find.text('5명 친구 받기'));
      // It is no use to ask for the others as well.
      expect(space.takeTold(), hasLength(1));
      expect(findText('답을 보내지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(space.service.book.value.requests.received, hasLength(5));
      expect(findTextContaining('친구 요청 5'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('one who took it back is no trouble', (tester) async {
      final space = await open(4);
      await pumpFriends(tester);
      await tap(tester, findText('손님1님 외 3명'));
      final gone = space.service.book.value.requests.received.first;
      space.server.answer(
        space.people['손님1']!.id,
        'DELETE',
        '/v1/friend-requests/${gone.id}',
      );
      await tap(tester, inSheet(find.text('모두 고르기')));
      await tap(tester, find.text('4명 친구 받기'));
      expect(findText('3명과 친구가 됐어요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('those in the roster are let into the ward at once', (
    tester,
  ) async {
    final space = await WardSpace.open(
      isMine: true,
      inside: 4,
      before: (space) {
        for (final name in space.people.keys.skip(3)) {
          space.wards.ask(space.ward, space.people[name]!);
        }
        space.wards.ask(space.ward, space.server.add('모르는이'), isInvited: false);
      },
    );
    await pumpWard(tester, space);
    expect(find.text('들어오게 하기'), findsNothing);
    expect(findTextContaining('72병동 참여 요청 9'), findsOneWidget);
    await tap(tester, findTextContaining('72병동 참여 요청 9'));
    expect(inSheet(findTextContaining('근무표에 있는 이름 8')), findsOneWidget);
    expect(inSheet(findTextContaining('근무표에 없는 이름 1')), findsOneWidget);
    expect(inSheet(findText('초대 없이 찾아온 사람')), findsOneWidget);
    await tap(tester, inSheet(find.text('모두 고르기')));
    await tap(tester, find.text('8명 들어오게 하기'));
    expect(findText('8명이 72병동에 들어왔어요'), findsOneWidget);
    expect(find.text('72병동 12'), findsOneWidget);
    expect(inSheet(find.byType(FriendRow)), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('fits large text on a narrow screen', (tester) async {
    await open(15);
    await pumpFriends(
      tester,
      size: const Size(320, 1200),
      textScale: 2,
      isDark: true,
    );
    await tap(tester, findText('손님1님 외 14명'));
    expect(tester.takeException(), isNull);
    await closeFriends(tester);
  });
}
