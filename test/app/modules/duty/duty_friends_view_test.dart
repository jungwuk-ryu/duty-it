import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_now.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meeting_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/overlap_weeks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  testWidgets('tells why friends need an account before asking for one', (
    tester,
  ) async {
    await FriendSpace.open(names: const [], isSignedIn: false);
    await pumpFriends(tester);

    expect(find.text('친구와 같이 쉬는 날 찾기'), findsOneWidget);
    expect(find.text('친구 추가'), findsNothing);
    await tester.tap(find.text('로그인하기'));
    await tester.pumpAndSettle();
    expect(find.text('로그인 화면'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('shows what a first friend would be good for', (tester) async {
    await FriendSpace.open(names: const []);
    await pumpFriends(tester);

    expect(find.text('첫 친구를 불러 볼까요?'), findsOneWidget);
    // My own coming days, with a place under them.
    expect(find.text('친구'), findsOneWidget);
    expect(find.byType(FriendsNow), findsNothing);
    await tester.tap(find.text('친구 추가').last);
    await tester.pumpAndSettle();
    expect(findText('여럿이 한꺼번에'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('puts what waits for my word first', (tester) async {
    final space = await FriendSpace.open(
      before: (space) {
        space.server.request(space.meet('유하린'), space.me);
        space.asks('김서연', 'PUT', '/v1/meetups/2026-12-13', {
          'friendIds': [space.numberFor('김서연')],
          'settled': false,
          'freeFromMinute': null,
          'freeUntilMinute': null,
        });
      },
    );
    await pumpFriends(tester);

    expect(findText('유하린님이 친구가 되고 싶어 해요'), findsOneWidget);
    expect(findText('12월 13일 (일)에 볼래요?'), findsOneWidget);
    expect(findText('나는 오프 · 종일 같이 쉼'), findsOneWidget);
    // It is no appointment before I said so.
    expect(find.text('약속'), findsNothing);

    space.takeTold();
    await tester.tap(find.text('좋아요'));
    await tester.pumpAndSettle();
    expect(space.takeTold(), [contains('"answer":"YES"')]);
    expect(findText('김서연님에게 알렸어요'), findsOneWidget);
    expect(find.text('캘린더에 저장'), findsOneWidget);
    expect(find.text('약속'), findsOneWidget);
    expect(findText('김서연님에게 좋다고 했어요'), findsOneWidget);

    await tester.tap(find.text('친구 받기'));
    await tester.pumpAndSettle();
    expect(space.server.areFriends(space.me, space.people['유하린']!), isTrue);
    expect(find.byType(WaitingForMe), findsNothing);
    expect(find.text('전체 3'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('turns a request down without telling anybody', (tester) async {
    final space = await FriendSpace.open(
      names: const [],
      before: (space) => space.server.request(space.meet('유하린'), space.me),
    );
    await pumpFriends(tester);

    await tester.tap(find.text('거절'));
    await tester.pumpAndSettle();
    expect(findTextContaining('알림은 가지 않아요'), findsOneWidget);
    expect(find.byType(WaitingForMe), findsNothing);
    expect(space.server.areFriends(space.me, space.people['유하린']!), isFalse);
    expect(find.text('첫 친구를 불러 볼까요?'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('blocks somebody who only asked', (tester) async {
    final space = await FriendSpace.open(
      names: const [],
      before: (space) => space.server.request(space.meet('유하린'), space.me),
    );
    await pumpFriends(tester);

    await tester.tap(find.byTooltip('유하린님 차단이나 신고'));
    await tester.pumpAndSettle();
    expect(find.text('친구 끊기'), findsNothing);
    await tester.tap(find.text('차단하기'));
    await tester.pumpAndSettle();
    expect(space.server.hasBlocked(space.me, space.people['유하린']!), isTrue);
    expect(find.byType(WaitingForMe), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('finds the first day all of us have off', (tester) async {
    await FriendSpace.open();
    await pumpFriends(tester);

    expect(find.byType(OverlapWeeks), findsOneWidget);
    expect(find.byType(MeetingDays), findsNothing);
    expect(findText('12월 13일 (일) 종일'), findsOneWidget);

    // With 서연 alone it is sooner.
    await tester.tap(find.text('박지우').hitTestable().at(1));
    await tester.pumpAndSettle();
    expect(findText('12월 9일 (수) 종일'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('asks for my own roster before looking for days', (tester) async {
    await FriendSpace.open(ids: '');
    await pumpFriends(tester);

    expect(findText('내 근무표를 넣으면 같이 비는 날 표시'), findsOneWidget);
    expect(findTextContaining('다 같이 비는 때'), findsNothing);
    await closeFriends(tester);
  });

  testWidgets('counts friends by day once they are many', (tester) async {
    final names = [for (var i = 1; i <= 14; i++) '친구$i'];
    final space = await FriendSpace.open(names: names);
    await pumpFriends(tester);

    expect(find.byType(MeetingDays), findsOneWidget);
    expect(find.byType(OverlapWeeks), findsNothing);
    expect(findText('종일 14명'), findsOneWidget);
    expect(findTextContaining('12월 13일 (일)  나는 오프'), findsOneWidget);
    // One row for all of them, not one each.
    expect(find.text('모든 친구 · 14명'), findsOneWidget);

    await tester.tap(find.text('이날 볼 사람 고르기'));
    await tester.pumpAndSettle();
    expect(find.text('12월 13일 (일)에 볼 사람'), findsOneWidget);
    // Nobody is asked before I say whom.
    expect(find.text('친구를 골라 주세요'), findsOneWidget);
    expect(space.line.told, isEmpty);
    await closeFriends(tester);
  });

  testWidgets('keeps to a group, and leaves it when it is gone', (
    tester,
  ) async {
    late int group;
    final space = await FriendSpace.open(
      before: (space) {
        final answer = space.server.answer(
          space.me.id,
          'POST',
          '/v1/friend-groups',
          body: {
            'name': '입사 동기',
            'friendIds': [space.numbers['박지우']],
          },
        );
        group = (answer.$2! as Map)['id'] as int;
      },
    );
    await pumpFriends(tester);

    await tester.tap(find.text('입사 동기 1'));
    await tester.pumpAndSettle();
    expect(space.duty.space.friends.scope.value, FriendScope.group(group));
    expect(findText('1명 · 나만 보는 그룹'), findsOneWidget);
    expect(find.text('김서연'), findsNothing);

    space.server.answer(space.me.id, 'DELETE', '/v1/friend-groups/$group');
    await space.service.refresh();
    await tester.pumpAndSettle();
    expect(find.text('김서연'), findsWidgets);
    await closeFriends(tester);
  });

  testWidgets('starts the groups where everything else starts', (tester) async {
    await FriendSpace.open();
    await pumpFriends(tester, size: const Size(1200, 1600));
    final everybody = find.widgetWithText(CategoryTag, '전체 2');
    expect(tester.getTopLeft(everybody).dx, lessThan(40));
    await closeFriends(tester);
  });

  testWidgets('says until when it knows of friends', (tester) async {
    final space = await FriendSpace.open();
    await pumpFriends(tester);
    expect(findTextContaining('까지 받은 거예요'), findsNothing);

    space.duty.now = space.duty.now.add(const Duration(hours: 26));
    space.line.trouble = 0;
    await space.service.refresh();
    // The page looks at the clock once a minute.
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(findText('친구 근무는 12월 8일 12:00까지 받은 것'), findsOneWidget);
    expect(find.text('박지우'), findsWidgets);
    await closeFriends(tester);
  });

  testWidgets('offers to try again when nothing came at all', (tester) async {
    final space = await FriendSpace.open(isSilent: true);
    await pumpFriends(tester);
    expect(findText('친구를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('친구 추가'), findsNothing);

    space.line.trouble = null;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('박지우'), findsWidgets);
    await closeFriends(tester);
  });

  testWidgets('shows friends less of me by a tap on them', (tester) async {
    final space = await FriendSpace.open();
    await pumpFriends(tester);

    await tester.tap(findText('근무 · 쉬는 날').first);
    await tester.pumpAndSettle();
    space.takeTold();
    await tester.tap(findText('데이, 이브닝, 나이트와 시각'));
    await tester.pumpAndSettle();
    expect(space.takeTold(), hasLength(1));
    expect(
      space.server.sharesOf(space.me, space.people['김서연']!)['duty'],
      isFalse,
    );
    expect(space.friend('김서연').shares.shows(SharePart.duty), isFalse);
    expect(space.friend('박지우').shares.shows(SharePart.duty), isTrue);
    await closeFriends(tester);
  });

  for (final (name, count) in [('few', 5), ('many', 16)]) {
    testWidgets('fits large text, narrow and in the dark, with $name', (
      tester,
    ) async {
      await FriendSpace.open(
        names: [for (var i = 1; i <= count; i++) '남궁다솜이$i'],
        before: (space) =>
            space.server..request(space.meet('독고아름다운하늘별'), space.me),
      );
      await pumpFriends(
        tester,
        size: const Size(320, 5200),
        textScale: 2,
        isDark: true,
      );
      expect(tester.takeException(), isNull);
      await closeFriends(tester);
    });
  }
}
