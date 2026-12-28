import 'dart:async';

import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/invitation_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sharing_sheet.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

/// Opens a sheet over the tab about friends.
Future<void> _open(
  WidgetTester tester,
  Future<void> Function(BuildContext context) show, {
  Size size = const Size(390, 1400),
  double textScale = 1,
}) async {
  await pumpFriends(tester, size: size, textScale: textScale);
  unawaited(show(tester.element(find.byType(DutyFriendsView))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The row of [name] in the sheet that is in front.
Finder _row(String name) => find.descendant(
  of: find.byType(ConditionSheet).last,
  matching: find.widgetWithText(FriendRow, name),
);

void main() {
  group('a day with friends', () {
    testWidgets('is asked about with the words that will go out', (
      tester,
    ) async {
      final space = await FriendSpace.open();
      await _open(
        tester,
        (context) => MeetupSheet.show(
          context,
          dutyDate('2026-12-13'),
          chosen: [space.friend('김서연')],
        ),
      );
      expect(findText('12월 13일(일)에 볼래? 나는 하루 종일 비어.'), findsOneWidget);
      await _tap(tester, _row('박지우'));
      space.takeTold();
      await _tap(tester, find.text('2명에게 물어보기'));

      expect(space.takeTold(), [
        allOf(
          startsWith('PUT /v1/meetups/2026-12-13'),
          contains('"settled":false'),
        ),
      ]);
      expect(find.byType(ConditionSheet), findsNothing);
      expect(findText('2명에게 물어봤어요'), findsOneWidget);
      expect(findText('김서연 · 박지우님에게 물어봤어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is put down at once when it is settled already', (
      tester,
    ) async {
      final space = await FriendSpace.open();
      await _open(
        tester,
        (context) => MeetupSheet.show(
          context,
          dutyDate('2026-12-13'),
          chosen: [space.friend('김서연')],
        ),
      );
      await _tap(tester, find.text('묻지 않고 약속으로 적기'));
      expect(space.service.book.value.meetups.hosting.single.isSettled, isTrue);
      expect(findText('약속을 적고 친구에게 알렸어요'), findsOneWidget);
      expect(findText('김서연님과 만나요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('can be called off, and be taken back', (tester) async {
      final space = await FriendSpace.open(
        before: (space) => space.server.answer(
          space.me.id,
          'PUT',
          '/v1/meetups/2026-12-13',
          body: {
            'friendIds': [space.numbers['김서연']],
            'settled': true,
            'freeFromMinute': null,
            'freeUntilMinute': null,
          },
        ),
      );
      await _open(
        tester,
        (context) => MeetupSheet.show(context, dutyDate('2026-12-13')),
      );
      space.takeTold();
      await _tap(tester, find.text('약속 취소'));
      expect(find.text('약속'), findsNothing);
      // Nobody hears of it while it can be taken back.
      expect(space.takeTold(), isEmpty);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(find.text('약속'), findsOneWidget);
      await closeFriends(tester);
      expect(space.takeTold(), isEmpty);
    });

    testWidgets('says whose roster is not known', (tester) async {
      final space = await FriendSpace.open(
        before: (space) => space.people['박지우']!.duties.remove('2026-12-13'),
      );
      await _open(
        tester,
        (context) => MeetupSheet.show(
          context,
          dutyDate('2026-12-13'),
          chosen: space.service.book.value.friends,
        ),
      );
      expect(find.text('이날 근무를 몰라요 1'), findsNothing);
      expect(findTextContaining('이날 근무를 몰라요'), findsOneWidget);
      // Only who can come is picked from the start.
      expect(find.text('1명에게 물어보기'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('changes an answer that was given', (tester) async {
    final space = await FriendSpace.open(
      before: (space) => space.asks('김서연', 'PUT', '/v1/meetups/2026-12-13', {
        'friendIds': [space.numberFor('김서연')],
        'settled': true,
        'freeFromMinute': 600,
        'freeUntilMinute': null,
      }),
    );
    await _open(
      tester,
      (context) => InvitationSheet.show(context, dutyDate('2026-12-13')),
    );
    expect(findText('김서연님과 만나는 날이에요'), findsOneWidget);
    expect(findTextContaining('김서연님은 10:00부터 비어요'), findsOneWidget);
    // Nobody asked me, but I can still say no.
    await _tap(tester, find.text('어려워요'));
    expect(space.service.book.value.meetups.invited.single.comes, isFalse);
    expect(find.text('캘린더에 저장'), findsNothing);
    await closeFriends(tester);
  });

  group('a friend', () {
    testWidgets('has their month and the days off we share', (tester) async {
      final space = await FriendSpace.open();
      await _open(
        tester,
        (context) => FriendSheet.show(context, space.numbers['김서연']!),
      );
      expect(find.text('12월 근무'), findsOneWidget);
      expect(findText('같이 쉬는 날 3일'), findsOneWidget);
      expect(findText('9, 13, 20일'), findsOneWidget);
      await _tap(tester, find.text('1월'));
      expect(findText('1월 근무표가 아직 없어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is let go of silently, and can come back', (tester) async {
      final space = await FriendSpace.open();
      await _open(
        tester,
        (context) => FriendSheet.show(context, space.numbers['김서연']!),
      );
      await _tap(tester, find.text('친구 끊기 · 차단'));
      space.takeTold();
      await _tap(tester, find.text('친구 끊기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(space.service.book.value.friends.map((it) => it.name), ['박지우']);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(space.service.book.value.friends, hasLength(2));
      await closeFriends(tester);
      expect(space.takeTold(), isEmpty);
    });

    testWidgets('sees less at once, and nobody else does', (tester) async {
      final space = await FriendSpace.open();
      await _open(
        tester,
        (context) => SharingSheet.show(context, [space.numbers['김서연']!]),
      );
      await _tap(tester, find.text('지금 상태'));
      expect(
        space.server.sharesOf(space.me, space.people['김서연']!)['status'],
        isTrue,
      );
      expect(
        space.server.sharesOf(space.me, space.people['박지우']!)['status'],
        isFalse,
      );
      await closeFriends(tester);
    });

    testWidgets('that was not saved goes back to how it was', (tester) async {
      final space = await FriendSpace.open();
      await _open(
        tester,
        (context) => SharingSheet.show(context, [space.numbers['김서연']!]),
      );
      space.line.trouble = 500;
      await _tap(tester, find.text('지금 상태'));
      expect(space.friend('김서연').shares.shows(SharePart.status), isFalse);
      expect(findTextContaining('못했어요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('puts friends into a group of their own', (tester) async {
    final space = await FriendSpace.open();
    await _open(tester, GroupSheet.show);
    await tester.enterText(find.byType(TextField), '등산');
    await _tap(tester, _row('박지우'));
    await _tap(tester, find.text('그룹 만들기 · 1명'));
    expect(space.service.book.value.groups.single.name, '등산');
    expect(space.service.book.value.groups.single.friendIds, [
      space.numbers['박지우'],
    ]);
    await closeFriends(tester);
  });

  group('a room', () {
    Future<void> join(FriendSpace space, String name) async {
      space.meet(name).works('2026-12-08', 'D D D D D O O D D D D D O O');
      final id = space.service.room.room.value!.id;
      space.asks(
        name,
        'POST',
        '/v1/friend-rooms/open/${space.server.tokenOf(id)}/join',
      );
    }

    testWidgets('makes friends of everybody in it', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await _open(tester, FriendRoomSheet.show);
      // It has a name already that is right for anybody.
      expect(find.text('12월 8일 모임'), findsOneWidget);
      await _tap(tester, find.text('입사 동기'));
      await _tap(tester, find.text('방 열기').last);
      final room = space.service.room.room.value!;
      expect(room.name, '입사 동기');
      expect(find.text(room.code), findsOneWidget);
      expect(find.text('들어오길 기다리고 있어요'), findsOneWidget);

      await join(space, '문가람');
      await join(space, '남도현');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('2명과 친구 되기'), findsOneWidget);

      await _tap(tester, find.byTooltip('남도현님 내보내기'));
      expect(find.text('1명과 친구 되기'), findsOneWidget);
      await _tap(tester, find.text('1명과 친구 되기'));
      expect(findText('문가람님과 친구가 됐어요'), findsOneWidget);
      expect(findText('문가람님과 같이 쉬는 날'), findsOneWidget);
      expect(findText('12월 13일 (일) 종일'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['남도현']!), isFalse);

      await _tap(tester, find.text('함께에서 보기'));
      final group = space.service.book.value.groups.single;
      expect(space.duty.space.friends.scope.value, FriendScope.group(group.id));
      await closeFriends(tester);
    });

    testWidgets('waits for me while its sheet is away', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await _open(tester, FriendRoomSheet.show);
      await _tap(tester, find.text('방 열기').last);
      final code = space.service.room.room.value!.code;
      Navigator.of(tester.element(find.byType(ConditionSheet))).pop();
      await tester.pumpAndSettle();

      unawaited(
        AddFriendSheet.show(tester.element(find.byType(DutyFriendsView))),
      );
      await tester.pumpAndSettle();
      await _tap(tester, findText('‘12월 8일 모임’ 방이 열려 있어요'));
      expect(find.text(code), findsOneWidget);

      await _tap(tester, find.text('방 닫기'));
      expect(space.service.room.room.value, isNull);
      expect(space.line.told.last, startsWith('DELETE /v1/friend-rooms/'));
      await closeFriends(tester);
    });

    testWidgets('does not take in somebody who was not seen', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await _open(tester, FriendRoomSheet.show);
      await _tap(tester, find.text('방 열기').last);
      await join(space, '문가람');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await join(space, '남도현');
      await _tap(tester, find.text('1명과 친구 되기'));
      expect(findTextContaining('남도현님이 막 들어왔어요'), findsOneWidget);
      expect(find.text('2명과 친구 되기'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['문가람']!), isFalse);
      await closeFriends(tester);
    });

    testWidgets('is found by its number, and gone into after a look', (
      tester,
    ) async {
      late int id;
      final space = await FriendSpace.open(
        names: const [],
        before: (space) {
          space.meet('문가람');
          final room =
              space.asks('문가람', 'POST', '/v1/friend-rooms', {'name': '61병동'})!
                  as Map;
          id = room['id'] as int;
        },
      );
      final code = space.server.codeOf(id);
      await _open(
        tester,
        (context) => FriendRoomSheet.show(context, joins: true),
      );
      await tester.enterText(
        find.byType(TextField),
        code == '9999' ? '9998' : '9999',
      );
      await tester.pumpAndSettle();
      expect(findTextContaining('번 방이 없어요'), findsOneWidget);

      await tester.enterText(find.byType(TextField), code);
      await tester.pumpAndSettle();
      expect(findTextContaining('번 방이 없어요'), findsNothing);
      expect(findText('문가람님이 열었어요 · 1명'), findsOneWidget);
      await _tap(tester, find.text('들어가기'));
      expect(findText('문가람님이 누르면 모두 친구가 돼요'), findsOneWidget);

      space.asks('문가람', 'POST', '/v1/friend-rooms/$id/complete', {
        'memberIds': [
          for (final member in space.service.room.room.value!.members)
            member.id,
        ],
      });
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(findText('문가람님과 친구가 됐어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says that it is over', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await _open(tester, FriendRoomSheet.show);
      await _tap(tester, find.text('방 열기').last);
      space.duty.now = space.duty.now.add(const Duration(minutes: 11));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('방이 닫혔어요'), findsOneWidget);
      await _tap(tester, find.text('처음부터 다시 하기'));
      expect(find.text('방 이름'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('asks for a name before others see it', (tester) async {
      final space = await FriendSpace.open(
        names: const [],
        before: (space) => space.me
          ..name = '별명입니다'
          ..hasChosen = false,
      );
      await _open(tester, FriendRoomSheet.show);
      expect(find.text('내 이름'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '김듀잇');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('방 열기').last);
      expect(space.me.name, '김듀잇');
      expect(find.text('김듀잇 (나)'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('changes the name friends see', (tester) async {
    final space = await FriendSpace.open();
    await _open(tester, MyNameSheet.show);
    expect(find.text('나'), findsWidgets);
    await tester.enterText(find.byType(TextField), '  김듀잇 ');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('저장'));
    expect(space.me.name, '김듀잇');
    expect(findText('김듀잇'), findsOneWidget);
    await closeFriends(tester);
  });

  group('the list', () {
    testWidgets('finds friends by the first consonants', (tester) async {
      await FriendSpace.open(names: const ['김서연', '박지우', '이하은']);
      await _open(tester, (_) => FriendListView.open());
      expect(find.text('친구 3명'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'ㅈㅇ');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FriendRow, '박지우'), findsOneWidget);
      expect(find.widgetWithText(FriendRow, '김서연'), findsNothing);
      await tester.enterText(find.byType(TextField), '없는사람');
      await tester.pumpAndSettle();
      expect(find.byType(FriendRow), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('shows several at once less', (tester) async {
      final space = await FriendSpace.open(names: const ['김서연', '박지우', '이하은']);
      await _open(tester, (_) => FriendListView.open(picks: true));
      await _tap(tester, find.widgetWithText(FriendRow, '김서연'));
      await _tap(tester, find.widgetWithText(FriendRow, '이하은'));
      await _tap(tester, find.text('보이는 것'));
      space.takeTold();
      await _tap(tester, find.text('데이, 이브닝, 나이트와 시각'));
      expect(space.takeTold(), hasLength(1));
      expect(
        [
          for (final name in ['김서연', '박지우', '이하은'])
            space.friend(name).shares.shows(SharePart.duty),
        ],
        [false, true, false],
      );
      await closeFriends(tester);
    });
  });

  testWidgets('fits large text on a narrow screen', (tester) async {
    final space = await FriendSpace.open(names: const ['남궁다솜이', '독고하늘']);
    for (final show in <Future<void> Function(BuildContext context)>[
      (context) => FriendSheet.show(context, space.numbers['남궁다솜이']!),
      (context) => MeetupSheet.show(
        context,
        dutyDate('2026-12-13'),
        chosen: space.service.book.value.friends,
      ),
      (context) => SharingSheet.show(context, [space.numbers['남궁다솜이']!]),
      GroupSheet.show,
      AddFriendSheet.show,
      FriendRoomSheet.show,
      (context) => FriendRoomSheet.show(context, joins: true),
      MyNameSheet.show,
    ]) {
      await _open(tester, show, size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    await closeFriends(tester);
  });
}
