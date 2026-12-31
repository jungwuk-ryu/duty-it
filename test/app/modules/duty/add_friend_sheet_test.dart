import 'dart:async';

import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/friend_invite.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/send_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/two_of_us.dart';
import 'package:duty_it/app/widgets/code_camera.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/code_phone.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/sharing_phone.dart';
import '../../../helpers/shown_text.dart';
import '../../../helpers/ward_space.dart';

/// Every page for links the website can have.
const _all = {'f', 'r', 'o', 'd'};

Future<void> _open(
  WidgetTester tester, [
  Future<void> Function(BuildContext context) show = AddFriendSheet.show,
]) async {
  await pumpFriends(tester, size: const Size(390, 1500));
  unawaited(show(tester.element(find.byType(DutyFriendsView))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Lets the sheet look at the server once more.
Future<void> _wait(WidgetTester tester, [int seconds = 4]) async {
  await tester.pump(Duration(seconds: seconds));
  await tester.pumpAndSettle();
}

String _code(WidgetTester tester) =>
    tester.widget<QrView>(find.byType(QrView)).text;

/// The code [name] shows on their phone.
String _codeOf(FriendSpace space, String name) =>
    (space.asks(name, 'POST', '/v1/friend-links', {'kind': 'QR'})!
            as Map)['url']
        as String;

/// Has [name] gather others, and gives the number of it.
int _gather(FriendSpace space, String name, {String as = '12월 8일 모임'}) =>
    (space.asks(name, 'POST', '/v1/friend-rooms', {'name': as})! as Map)['id']
        as int;

/// Has [name] come to where I gather them.
void _come(FriendSpace space, String name) {
  space.meet(name).works('2026-12-08', 'D D D D D O O D D D D D O O');
  final id = space.service.room.room.value!.id;
  space.asks(
    name,
    'POST',
    '/v1/friend-rooms/open/${space.server.tokenOf(id)}/join',
  );
}

/// Has the host [name] say yes to all who came.
void _complete(FriendSpace space, String name, int id) =>
    space.asks(name, 'POST', '/v1/friend-rooms/$id/complete', {
      'memberIds': [
        for (final member in space.service.room.room.value!.members) member.id,
      ],
    });

void main() {
  group('my code', () {
    testWidgets('is there at once, with my name under it', (tester) async {
      final space = await FriendSpace.open();
      await _open(tester);
      expect(_code(tester), startsWith('https://www.dutyit.net/f/'));
      expect(
        find.descendant(
          of: find.byType(AddFriendSheet),
          matching: find.text('나'),
        ),
        findsOneWidget,
      );
      // Nothing was opened that others would have to come to.
      expect(space.takeTold(), ['POST /v1/friend-links {"kind":"QR"}']);
      // This phone cannot scan.
      expect(findText('QR 찍기'), findsNothing);
      expect(findTextContaining('‘QR 찍기’로 비추면'), findsOneWidget);
      expect(find.text('12:10까지 쓸 수 있어요'), findsOneWidget);

      await _tap(tester, find.text('나').last);
      expect(find.byType(MyNameSheet), findsOneWidget);
      expect(findTextContaining('닉네임과 따로예요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says who scanned it, and goes on to the next', (tester) async {
      final space = await FriendSpace.open(
        pages: _all,
        before: (space) {
          space.meet('하은').works('2026-12-08', 'O O O');
          space.meet('다온');
        },
      );
      await _open(tester);
      expect(findText('친구가 카메라로 비추면 바로 친구가 돼요'), findsOneWidget);
      await _wait(tester);
      expect(find.byType(FriendsMade), findsNothing);

      final token = Uri.parse(_code(tester)).pathSegments.last;
      space.asks('하은', 'POST', '/v1/friend-links/open/$token/accept');
      await _wait(tester);
      expect(find.text('하은님과 친구가 됐어요'), findsOneWidget);
      expect(find.byType(TwoOfUs), findsOneWidget);
      expect(findText('12월 9일 (수)에 종일 같이 쉬어요'), findsOneWidget);
      expect(space.service.book.value.friends, hasLength(3));

      await _tap(tester, find.text('더 추가하기'));
      expect(find.byType(QrView), findsOneWidget);
      final next = Uri.parse(_code(tester)).pathSegments.last;
      space.asks('다온', 'POST', '/v1/friend-links/open/$next/accept');
      await _wait(tester);
      expect(find.text('다온님과 친구가 됐어요'), findsOneWidget);
      await _tap(tester, find.text('함께에서 보기'));
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('changes while the sheet stays open', (tester) async {
      final space = await FriendSpace.open();
      await _open(tester);
      final first = _code(tester);
      space.duty.now = space.duty.now.add(const Duration(minutes: 6));
      await _wait(tester);
      expect(_code(tester), isNot(first));
      await closeFriends(tester);
    });

    testWidgets('needs an account', (tester) async {
      final space = await FriendSpace.open(isSignedIn: false);
      await _open(tester);
      expect(find.byType(QrView), findsNothing);
      await _tap(tester, find.widgetWithText(ConditionSheet, '로그인'));
      await _tap(tester, find.text('로그인').last);
      expect(find.text('로그인 화면'), findsOneWidget);
      space.signIn();
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.byType(QrView), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('leads to every other way and back', (tester) async {
      await FriendSpace.open(pages: _all);
      await _open(tester);
      for (final (way, sheet) in [
        ('코드 입력', FriendRoomSheet),
        ('여럿이 한꺼번에', FriendRoomSheet),
        ('카톡·문자 초대', SendLinkSheet),
      ]) {
        await _tap(tester, findText(way));
        expect(find.byType(sheet), findsOneWidget, reason: way);
        expect(find.byType(ConditionSheet), findsOneWidget);
        await _tap(tester, find.byTooltip('뒤로'));
        expect(find.byType(sheet), findsNothing, reason: way);
        expect(find.byType(QrView), findsOneWidget);
      }
      await closeFriends(tester);
    });
  });

  group('my digits', () {
    Future<void> digits(WidgetTester tester) async {
      await _open(tester);
      await _tap(tester, find.text('내 코드'));
    }

    testWidgets('are for one friend, whom I say yes to', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await digits(tester);
      final room = space.service.room.room.value!;
      expect(find.text(room.code), findsOneWidget);
      expect(find.byType(QrView), findsNothing);
      expect(find.text('12:10까지 쓸 수 있어요'), findsOneWidget);
      // Every other way stays where it was.
      expect(findText('여럿이 한꺼번에'), findsOneWidget);

      _come(space, '하은');
      await _wait(tester, 3);
      expect(find.text('하은님이 들어왔어요'), findsOneWidget);
      await _tap(tester, find.text('하은님과 친구 되기'));
      expect(find.text('하은님과 친구가 됐어요'), findsOneWidget);
      await _tap(tester, find.text('더 추가하기'));
      expect(find.byType(QrView), findsOneWidget);
      expect(space.service.book.value.friends.single.name, '하은');
      // Two alone are no group.
      expect(space.service.book.value.groups, isEmpty);
      await closeFriends(tester);
    });

    testWidgets('go on when it was somebody I do not know', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await digits(tester);
      final code = space.service.room.room.value!.code;
      _come(space, '하은');
      await _wait(tester, 3);
      await _tap(tester, find.byTooltip('하은님 내보내기'));
      expect(find.text(code), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['하은']!), isFalse);
      await closeFriends(tester);
    });

    testWidgets('are over once I show my QR code again', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await digits(tester);
      final id = space.service.room.room.value!.id;
      await _tap(tester, find.text('내 QR'));
      expect(find.byType(QrView), findsOneWidget);
      expect(space.service.room.room.value, isNull);
      expect(space.line.told.last, startsWith('DELETE /v1/friend-rooms/$id/'));
      await closeFriends(tester);
    });

    testWidgets('are renewed when their time is over', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await digits(tester);
      final before = space.service.room.room.value!;
      space.duty.now = space.duty.now.add(const Duration(minutes: 11));
      await _wait(tester, 3);
      final after = space.service.room.room.value!;
      expect(after.id, isNot(before.id));
      expect(find.text(after.code), findsOneWidget);
      expect(find.text('12:21까지 쓸 수 있어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('say so when there are none', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await _open(tester);
      space.line.trouble = 0;
      await _tap(tester, find.text('내 코드'));
      expect(findTextContaining('연결하지 못했어요'), findsOneWidget);
      space.line.trouble = null;
      await _tap(tester, find.text('다시 하기'));
      expect(find.text(space.service.room.room.value!.code), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('scanning', () {
    Future<(FriendSpace, CodePhone)> scene(
      WidgetTester tester, {
      String answer = 'reading',
    }) async {
      final phone = CodePhone(tester)..answer = answer;
      final space = await FriendSpace.open(
        before: (space) {
          space.meet('하은').works('2026-12-08', 'D D D D D O O');
          space.meet('다온');
        },
      );
      await _open(tester);
      await _tap(tester, findText('QR 찍기'));
      return (space, phone);
    }

    testWidgets('makes friends at once', (tester) async {
      final (space, phone) = await scene(tester);
      expect(find.byType(CodeCamera), findsOneWidget);
      expect(phone.asked, ['start']);
      await phone.sees(_codeOf(space, '하은'));
      expect(find.text('하은님과 친구가 됐어요'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['하은']!), isTrue);
      expect(phone.asked, ['start', 'stop']);
      phone.putAway();
      await closeFriends(tester);
    });

    testWidgets('goes to where others are gathered', (tester) async {
      final (space, phone) = await scene(tester);
      final id = _gather(space, '하은');
      await phone.sees('https://www.dutyit.net/r/${space.server.tokenOf(id)}');
      expect(find.text('하은님을 기다리고 있어요'), findsOneWidget);
      _complete(space, '하은', id);
      await _wait(tester, 3);
      expect(find.text('하은님과 친구가 됐어요'), findsOneWidget);
      phone.putAway();
      await closeFriends(tester);
    });

    testWidgets('says why nothing came of a code', (tester) async {
      final (space, phone) = await scene(tester);
      await phone.sees('https://example.com/f/something');
      expect(findText('듀잇 친구의 QR이 아니에요'), findsOneWidget);
      final mine = space.server.answer(
        space.me.id,
        'POST',
        '/v1/friend-links',
        body: {'kind': 'QR'},
      );
      await phone.sees((mine.$2! as Map)['url'] as String);
      expect(findTextContaining('내 QR이에요'), findsOneWidget);
      await phone.sees('https://www.dutyit.net/f/longgone1');
      expect(findTextContaining('시간이 지난 QR이에요'), findsOneWidget);
      await phone.sees(_codeOf(space, '김서연'));
      expect(findText('김서연님과는 이미 친구예요'), findsOneWidget);
      expect(find.byType(CodeCamera), findsOneWidget);

      // The same code is asked about once while it stays before the camera.
      space.line.asked.clear();
      await phone.sees('https://www.dutyit.net/f/longgone2');
      await phone.sees('https://www.dutyit.net/f/longgone2');
      expect(
        space.line.asked.where((it) => it.contains('longgone2')),
        hasLength(1),
      );
      phone.putAway();
      await closeFriends(tester);
    });

    testWidgets('leads to the settings where the camera is off', (
      tester,
    ) async {
      final (_, phone) = await scene(tester, answer: 'refused');
      expect(find.byType(CodeCamera), findsNothing);
      expect(findTextContaining('카메라가 꺼져 있어요'), findsOneWidget);
      expect(find.text('설정에서 켜기'), findsOneWidget);
      await _tap(tester, find.text('코드로 입력하기'));
      expect(find.byType(TextField), findsOneWidget);
      phone.putAway();
      await closeFriends(tester);
    });
  });

  group('a code', () {
    testWidgets('leads to whoever shows it', (tester) async {
      final space = await FriendSpace.open(
        names: const [],
        before: (space) =>
            space.meet('하은').works('2026-12-08', 'D D D D D O O'),
      );
      final id = _gather(space, '하은');
      await _open(tester);
      await _tap(tester, findText('코드 입력'));
      await tester.enterText(find.byType(TextField), '9999');
      await tester.pumpAndSettle();
      expect(findTextContaining('9999 코드가 없어요'), findsOneWidget);
      await tester.enterText(find.byType(TextField), space.server.codeOf(id));
      await tester.pumpAndSettle();
      expect(findTextContaining('코드가 없어요'), findsNothing);
      await _tap(tester, find.text('하은님과 친구 되기'));
      expect(find.text('하은님을 기다리고 있어요'), findsOneWidget);

      _complete(space, '하은', id);
      await _wait(tester, 3);
      expect(find.text('하은님과 친구가 됐어요'), findsOneWidget);
      // Two alone are no group, and nobody has to be told of one.
      expect(
        find.descendant(
          of: find.byType(FriendsMade),
          matching: findTextContaining('모임'),
        ),
        findsNothing,
      );
      await _tap(tester, find.text('함께에서 보기'));
      expect(space.service.book.value.groups, isEmpty);
      expect(space.duty.space.friends.scope.value, isNull);
      await closeFriends(tester);
    });

    testWidgets('may be a whole message, which leads to who sent it', (
      tester,
    ) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(
        names: const [],
        before: (space) =>
            space.meet('하은').works('2026-12-08', 'D D D D D O O'),
      );
      final link = space.asks('하은', 'POST', '/v1/friend-links', {
        'kind': 'ONE',
      });
      final token = Uri.parse((link! as Map)['url'] as String)
          .pathSegments
          .last;
      final message = FriendInvite.messageFor(token, line: '하은님이 불러요');
      await _open(tester);
      await _tap(tester, findText('코드 입력'));
      await _tap(tester, find.text('받은 메시지 붙여넣기'));
      expect(findTextContaining('복사한 초대가 없어요'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Put into the field itself it is the same.
      await tester.enterText(find.byType(TextField), message);
      await tester.pumpAndSettle();
      expect(find.text('하은님이 근무를 같이 보자고 해요'), findsOneWidget);
      await _tap(tester, find.byTooltip('뒤로'));
      expect(find.byType(TextField), findsOneWidget);

      phone.copied.add(message);
      await _tap(tester, find.text('받은 메시지 붙여넣기'));
      await _tap(tester, find.text('친구 되기'));
      expect(find.text('하은님과 친구가 됐어요'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['하은']!), isTrue);
      await closeFriends(tester);
    });

    testWidgets('may be four digits among other words', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(
        names: const [],
        before: (space) => space.meet('하은'),
      );
      final id = _gather(space, '하은');
      phone.copied.add('코드 ${space.server.codeOf(id)}이야');
      await _open(tester);
      await _tap(tester, findText('코드 입력'));
      await _tap(tester, find.text('받은 메시지 붙여넣기'));
      expect(find.text('하은님과 친구 되기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says when I tried too often', (tester) async {
      await FriendSpace.open();
      await _open(
        tester,
        (context) => AddFriendSheet.show(context, way: AddFriendWay.code),
      );
      for (var i = 0; i < 6; i++) {
        await tester.enterText(find.byType(TextField), '900$i');
        await tester.pumpAndSettle();
      }
      expect(findTextContaining('10분 뒤에 다시'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is left without anybody waiting', (tester) async {
      final space = await FriendSpace.open(before: (it) => it.meet('하은'));
      final id = _gather(space, '하은');
      await _open(
        tester,
        (context) => AddFriendSheet.show(context, way: AddFriendWay.code),
      );
      await tester.enterText(find.byType(TextField), space.server.codeOf(id));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('하은님과 친구 되기'));
      await _tap(tester, find.text('그만두기'));
      expect(space.service.room.room.value, isNull);
      expect(space.line.told.last, startsWith('DELETE /v1/friend-rooms/$id/'));
      expect(find.byType(QrView), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('several at once', () {
    Future<void> gather(WidgetTester tester) async {
      await _open(tester);
      await _tap(tester, findText('여럿이 한꺼번에'));
    }

    testWidgets('become friends without a word about a room', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await gather(tester);
      final room = space.service.room.room.value!;
      // The code is there without anything to fill in.
      expect(find.byType(TextField), findsNothing);
      expect(find.text(room.code), findsOneWidget);
      expect(_code(tester), room.url);
      expect(find.text('친구를 기다리고 있어요'), findsOneWidget);
      expect(findTextContaining('방'), findsNothing);

      for (final name in ['문가람', '남도현', '도아라']) {
        _come(space, name);
      }
      await _wait(tester, 3);
      expect(find.text('3명과 친구 되기'), findsOneWidget);
      await _tap(tester, find.byTooltip('남도현님 내보내기'));
      await _tap(tester, find.text('2명과 친구 되기'));
      expect(find.text('2명과 친구가 됐어요'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['남도현']!), isFalse);

      // The group can be named once there is one.
      expect(findText('‘12월 8일 모임’ 그룹'), findsOneWidget);
      await _tap(tester, find.text('이름 바꾸기'));
      expect(find.byType(GroupSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(GroupSheet))).pop();
      await tester.pumpAndSettle();

      await _tap(tester, find.text('함께에서 보기'));
      final group = space.service.book.value.groups.single;
      expect(space.duty.space.friends.scope.value, FriendScope.group(group.id));
      await closeFriends(tester);
    });

    testWidgets('are nobody’s hindrance when nobody came', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await gather(tester);
      final id = space.service.room.room.value!.id;
      await _tap(tester, find.byTooltip('뒤로'));
      expect(space.service.room.room.value, isNull);
      expect(space.line.told.last, startsWith('DELETE /v1/friend-rooms/$id/'));

      // Adding a friend starts afresh, whatever was open.
      expect(find.byType(QrView), findsOneWidget);
      await _tap(tester, findText('여럿이 한꺼번에'));
      expect(space.service.room.room.value!.id, isNot(id));
      Navigator.of(tester.element(find.byType(ConditionSheet))).pop();
      await tester.pumpAndSettle();
      expect(space.service.room.room.value, isNull);
      await closeFriends(tester);
    });

    testWidgets('are not shut out when I leave as they come', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await gather(tester);
      _come(space, '문가람');
      // The sheet has not seen them yet.
      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();
      expect(findText('친구 1명이 들어와 있어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('wait for me while I am elsewhere', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await gather(tester);
      _come(space, '문가람');
      _come(space, '남도현');
      await _wait(tester, 3);
      Navigator.of(tester.element(find.byType(ConditionSheet))).pop();
      await tester.pumpAndSettle();

      unawaited(
        AddFriendSheet.show(tester.element(find.byType(DutyFriendsView))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(QrView), findsOneWidget);
      await _tap(tester, findText('친구 2명이 들어와 있어요'));
      expect(find.text('2명과 친구 되기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('are none I did not see', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await gather(tester);
      _come(space, '문가람');
      await _wait(tester, 3);
      _come(space, '남도현');
      await _tap(tester, find.text('1명과 친구 되기'));
      expect(findTextContaining('남도현님이 막 들어왔어요'), findsOneWidget);
      expect(find.text('2명과 친구 되기'), findsOneWidget);
      expect(space.server.areFriends(space.me, space.people['문가람']!), isFalse);
      await closeFriends(tester);
    });

    testWidgets('get a new code before the old one is over', (tester) async {
      final space = await FriendSpace.open(names: const []);
      await gather(tester);
      final before = space.service.room.room.value!;
      space.duty.now = space.duty.now.add(const Duration(minutes: 11));
      await _wait(tester, 3);
      final after = space.service.room.room.value!;
      expect(after.id, isNot(before.id));
      expect(after.status, FriendRoomStatus.open);
      expect(find.text(after.code), findsOneWidget);

      // With somebody there it is no use without them.
      _come(space, '문가람');
      await _wait(tester, 3);
      space.duty.now = space.duty.now.add(const Duration(minutes: 11));
      await _wait(tester, 3);
      expect(find.text('10분이 지났어요'), findsOneWidget);
      await _tap(tester, find.text('새 코드 받기'));
      expect(find.text('친구를 기다리고 있어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('come to a group that is there already', (tester) async {
      final space = await FriendSpace.open(
        names: const ['김서연'],
        before: (space) => space.server.answer(
          space.me.id,
          'POST',
          '/v1/friend-groups',
          body: {
            'name': '12월 1일 모임',
            'friendIds': [space.numbers['김서연']],
          },
        ),
      );
      final group = space.service.book.value.groups.single;
      await _open(
        tester,
        (context) => FriendRoomSheet.show(context, group: group),
      );
      expect(find.text('‘12월 1일 모임’에 더 부르기'), findsOneWidget);
      _come(space, '문가람');
      await _wait(tester, 3);
      await _tap(tester, find.text('1명과 친구 되기'));
      await _tap(tester, find.text('함께에서 보기'));
      // It is not taken for one of two who met by themselves.
      expect(
        space.service.book.value.groups.map((it) => it.name),
        contains('12월 1일 모임'),
      );
      await closeFriends(tester);
    });

    testWidgets('see the name I choose there', (tester) async {
      final space = await FriendSpace.open(
        names: const [],
        before: (space) => space.me
          ..name = '별명입니다'
          ..hasChosen = false,
      );
      await _open(tester);
      expect(find.text('별명입니다'), findsOneWidget);
      expect(find.text('바꾸기'), findsOneWidget);
      await _tap(tester, findText('여럿이 한꺼번에'));
      await _tap(tester, find.text('이름 정하기'));
      await tester.enterText(find.byType(TextField), '김듀잇');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('저장'));
      expect(space.me.name, '김듀잇');
      expect(find.text('이름 정하기'), findsNothing);
      await closeFriends(tester);
    });
  });

  testWidgets('a link to those who are gathered needs a login', (tester) async {
    final space = await FriendSpace.open(
      isSignedIn: false,
      before: (space) => space.meet('하은'),
    );
    final id = _gather(space, '하은', as: '입사 동기');
    await _open(
      tester,
      (context) =>
          FriendRoomSheet.show(context, token: space.server.tokenOf(id)),
    );
    expect(find.text('하은님이 불렀어요'), findsOneWidget);
    await _tap(tester, find.text('로그인하고 하은님과 친구 되기'));
    space.signIn();
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('하은님을 기다리고 있어요'), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('those of my ward are a tap away', (tester) async {
    final space = await WardSpace.open(friends: 1);
    await pumpWard(tester, space, size: const Size(390, 1800));
    unawaited(
      AddFriendSheet.show(tester.element(find.byType(DutyFriendsView))),
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(AddFriendSheet);
    Finder inSheet(String text) =>
        find.descendant(of: sheet, matching: findText(text));
    expect(inSheet('72병동에서 듀잇을 쓰는 동료'), findsOneWidget);
    // Whoever is a friend already is not among them.
    expect(inSheet('강예린'), findsNothing);
    expect(inSheet('추가'), findsNWidgets(4));

    space.takeTold();
    await _tap(tester, inSheet('박지수'));
    expect(space.takeTold().single, startsWith('POST '));
    expect(inSheet('수락을 기다리고 있어요'), findsOneWidget);
    await _tap(tester, inSheet('요청 취소'));
    expect(inSheet('추가'), findsNWidgets(4));
    await _tap(tester, inSheet('4명 더 보기'));
    expect(inSheet('추가'), findsNWidgets(8));
    await closeFriends(tester);
  });

  testWidgets('fits large text on a narrow screen', (tester) async {
    final space = await FriendSpace.open(
      names: const [],
      pages: _all,
      before: (space) => space.me.name = '남궁다솜이',
    );
    await pumpFriends(
      tester,
      size: const Size(320, 640),
      textScale: 2,
      isDark: true,
    );
    final context = tester.element(find.byType(DutyFriendsView));
    Future<void> fits(AddFriendWay way, [String? yes]) async {
      unawaited(AddFriendSheet.show(context, way: way));
      await tester.pumpAndSettle();
      if (yes != null) {
        _come(space, '독고하늘이');
        await _wait(tester, 3);
        await _tap(tester, find.text(yes));
      }
      expect(tester.takeException(), isNull, reason: way.name);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
    }

    // As a message first, and as a link once there is a page.
    await fits(AddFriendWay.message);
    await space.service.links.leads('https://www.dutyit.net/f/x');
    for (final way in [
      AddFriendWay.mine,
      AddFriendWay.digits,
      AddFriendWay.scan,
      AddFriendWay.code,
      AddFriendWay.message,
    ]) {
      await fits(way);
    }
    await fits(AddFriendWay.gather, '1명과 친구 되기');
    await closeFriends(tester);
  });
}
