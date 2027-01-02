import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/friends/friend_invite.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sample_together.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/friend_space.dart';
import '../../../helpers/sharing_phone.dart';
import '../../../helpers/shown_text.dart';

/// Every page for links the website can have.
const _all = {'f', 'r', 'o', 'd'};

Future<void> _open(
  WidgetTester tester,
  Future<void> Function(BuildContext context) show, {
  Size size = const Size(390, 1500),
  double textScale = 1,
  bool isDark = false,
}) async {
  await pumpFriends(tester, size: size, textScale: textScale, isDark: isDark);
  unawaited(show(tester.element(find.byType(DutyFriendsView))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _sendLink(BuildContext context) =>
    AddFriendSheet.show(context, way: AddFriendWay.message);

/// Has [name] make a link, and gives what stands at its end.
String _tokenFrom(FriendSpace space, String name, String kind) {
  final link = space.asks(name, 'POST', '/v1/friend-links', {'kind': kind});
  return Uri.parse((link! as Map)['url'] as String).pathSegments.last;
}

void main() {
  group('sending a link', () {
    testWidgets('gives each person one of their own', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, _sendLink);
      expect(find.text('나님이 근무를 같이 보자고 해요'), findsOneWidget);
      // What they get to see has none of my duties, and nor has this.
      expect(find.byType(SampleTogether), findsOneWidget);
      expect(findTextContaining('근무는 친구가 된 뒤에만 공개'), findsOneWidget);
      space.takeTold();

      await _tap(tester, find.text('보내기'));
      await _tap(tester, find.text('링크 복사'));
      expect(space.takeTold(), [
        'POST /v1/friend-links {"kind":"ONE"}',
        'POST /v1/friend-links {"kind":"ONE"}',
      ]);
      expect(
        phone.shared.single,
        startsWith('나님이 근무를 같이 보자고 해요\nhttps://www.dutyit.net/f/'),
      );
      expect(phone.shared.single, isNot(endsWith(phone.copied.single)));
      await closeFriends(tester);
      // What went out stays open.
      expect(space.takeTold(), isEmpty);
    });

    testWidgets('keeps a link that did not go out for the next try', (
      tester,
    ) async {
      final phone = SharingPhone(tester)..takes = false;
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, _sendLink);
      space.takeTold();
      await _tap(tester, find.text('보내기'));
      await _tap(tester, find.text('보내기'));
      expect(phone.shared.toSet(), hasLength(1));
      expect(space.takeTold(), ['POST /v1/friend-links {"kind":"ONE"}']);

      // Another kind needs another link, and nobody has the first.
      await _tap(tester, find.text('다른 일 하는 친구'));
      expect(space.takeTold(), [startsWith('DELETE /v1/friend-links/')]);
      expect(find.text('나님이 쉬는 날을 보냈어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('shows the days off the others will see', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, _sendLink);
      await _tap(tester, find.text('다른 일 하는 친구'));
      // E O D E E O O D D D E E O O from the 8th on, and today is over.
      expect(find.text('9일 수'), findsOneWidget);
      expect(find.text('13–14일 일–월'), findsOneWidget);
      expect(find.text('20–21일 일–월'), findsOneWidget);
      space.takeTold();
      await _tap(tester, find.text('여러 명에게 보내기'));
      await _tap(tester, find.text('링크 복사'));
      expect(space.takeTold(), [
        'POST /v1/friend-links {"kind":"DAYS_OFF_MANY"}',
      ]);
      expect(phone.copied.single, startsWith('https://www.dutyit.net/o/'));
      await closeFriends(tester);
    });

    testWidgets('says so when there is none to send', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, _sendLink);
      space.line.trouble = 0;
      await _tap(tester, find.text('링크 복사'));
      expect(findText('초대를 만들지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(phone.copied, isEmpty);
      await closeFriends(tester);
    });
  });

  group('a message while the website has no page', () {
    testWidgets('has all that is needed in it', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(before: (it) => it.meet('하은'));
      await _open(tester, _sendLink);
      expect(find.text('다른 일 하는 친구'), findsNothing);
      expect(findTextContaining('보낼 때 생성'), findsOneWidget);
      space.takeTold();
      await _tap(tester, find.text('보내기'));
      await _tap(tester, find.text('메시지 복사'));
      expect(space.takeTold(), [
        'POST /v1/friend-links {"kind":"ONE"}',
        'POST /v1/friend-links {"kind":"ONE"}',
      ]);
      final message = phone.shared.single;
      expect(message, startsWith('나님이 근무를 같이 보자고 해요\n'));
      // An address would lead to nothing.
      expect(message, isNot(contains('http')));
      expect(phone.copied.single, isNot(message));

      final invite = FriendInvite.findIn(message)! as InviteLink;
      space.asks('하은', 'POST', '/v1/friend-links/open/${invite.token}/accept');
      expect(space.server.areFriends(space.me, space.people['하은']!), isTrue);
      await closeFriends(tester);
    });

    testWidgets('takes over once a link turns out to lead nowhere', (
      tester,
    ) async {
      final phone = SharingPhone(tester);
      await FriendSpace.open();
      await _open(tester, _sendLink);
      final links = Get.find<FriendService>().links..isOpen.value = true;
      await tester.pumpAndSettle();
      await _tap(tester, find.text('다른 일 하는 친구'));
      await _tap(tester, find.text('간호사 친구'));
      await _tap(tester, find.text('보내기'));
      expect(findText('지금은 링크가 열리지 않아요. 메시지로 보내 주세요'), findsOneWidget);
      expect(links.isOpen.value, isFalse);
      expect(phone.shared, isEmpty);
      // What it says lies over the button for a while.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('보내기'));
      expect(phone.shared.single, isNot(contains('https://')));
      await closeFriends(tester);
    });

    testWidgets('becomes a link as soon as there is one', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(
        tester,
        (context) => AddFriendSheet.show(context, way: AddFriendWay.message),
      );
      expect(find.text('링크 복사'), findsOneWidget);
      await _tap(tester, find.text('링크 복사'));
      expect(phone.copied.single, startsWith('https://www.dutyit.net/f/'));
      expect(space.service.links.isOpen.value, isTrue);
      await closeFriends(tester);
    });
  });

  group('my roster on the web', () {
    testWidgets('is opened, changed and closed', (tester) async {
      final phone = SharingPhone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, DutyLinkSheet.show);
      space.takeTold();
      await _tap(tester, find.text('자는 시간 보이기'));
      // Nobody has it yet, so there is nothing to tell the server.
      expect(space.takeTold(), isEmpty);
      await _tap(tester, find.text('링크 만들기'));
      expect(space.takeTold(), [
        'PUT /v1/duty-link {"hidesPast":true,"showsSleep":false}',
      ]);
      await _tap(tester, find.text('링크 복사'));
      final first = phone.copied.single;
      expect(first, startsWith('https://www.dutyit.net/d/'));

      await _tap(tester, find.text('지난 근무 빼기'));
      expect(space.takeTold(), [
        'PUT /v1/duty-link {"hidesPast":false,"showsSleep":false}',
      ]);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('새 주소로 바꾸기'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('보내기'));
      expect(phone.shared.single, startsWith('나님의 근무표예요\n'));
      expect(phone.shared.single, isNot(endsWith(first)));
      await _tap(tester, find.text('링크 닫기'));
      expect(space.takeTold().last, 'DELETE /v1/duty-link');
      expect(find.text('링크 만들기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is a row among those who see my roster', (tester) async {
      final space = await FriendSpace.open(pages: _all);
      await pumpFriends(tester);
      await _tap(tester, find.text('링크로 보는 사람'));
      expect(find.byType(DutyLinkSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(DutyLinkSheet))).pop();
      await tester.pumpAndSettle();

      // Should the website no longer have such pages.
      space.line.pages.clear();
      await space.service.links.leads('https://www.dutyit.net/f/x');
      await tester.pumpAndSettle();
      expect(find.text('링크로 보는 사람'), findsNothing);
      await closeFriends(tester);
    });
  });

  group('a link I was sent', () {
    /// 하은 has the 13th off, as I do.
    Future<FriendSpace> scene({bool isSignedIn = true, bool hasName = true}) =>
        FriendSpace.open(
          isSignedIn: isSignedIn,
          before: (space) {
            space.meet('하은').works('2026-12-08', 'D D D D D O O');
            space.me.hasChosen = hasName;
          },
        );

    testWidgets('makes friends and shows nobody’s duties before', (
      tester,
    ) async {
      final space = await scene();
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      expect(find.text('하은님이 근무를 같이 보자고 해요'), findsOneWidget);
      // The week in it is a sample, and says so.
      Finder inSheet(Finder what) =>
          find.descendant(of: find.byType(ReceivedLinkSheet), matching: what);
      expect(inSheet(find.byType(SampleTogether)), findsOneWidget);
      expect(inSheet(find.text('예시')), findsOneWidget);
      expect(inSheet(findTextContaining('12월')), findsNothing);
      expect(tester.widgetList(inSheet(find.byType(StripDuty))), hasLength(14));
      expect(find.byType(DutyTextField), findsNothing);
      await _tap(tester, find.text('친구 되기'));
      expect(findText('하은님과 친구가 됐어요'), findsOneWidget);
      expect(space.service.book.value.friends, hasLength(3));
      await closeFriends(tester);
    });

    testWidgets('waits for a yes where it went to many', (tester) async {
      final space = await scene();
      final token = _tokenFrom(space, '하은', 'MANY');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      expect(find.text('하은님이 확인하면 연결'), findsOneWidget);
      await _tap(tester, find.text('친구 되기'));
      expect(find.text('친구 요청을 보냈어요'), findsOneWidget);
      await _tap(tester, find.text('확인'));
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('asks what to call me before others see it', (tester) async {
      final space = await scene(hasName: false);
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      await tester.enterText(find.byType(DutyTextField), '김듀잇');
      await tester.pumpAndSettle();
      space.takeTold();
      await _tap(tester, find.text('친구 되기'));
      expect(space.takeTold(), [
        'PUT /v1/my-profile {"name":"김듀잇"}',
        startsWith('POST /v1/friend-links/open/'),
      ]);
      await closeFriends(tester);
    });

    testWidgets('goes on after the login it needed', (tester) async {
      final space = await scene(isSignedIn: false);
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      await _tap(tester, find.text('로그인하고 친구 되기'));
      expect(find.text('로그인 화면'), findsOneWidget);
      space.signIn();
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(findText('하은님과 친구가 됐어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('waits for a name after the login of somebody new', (
      tester,
    ) async {
      final space = await scene(isSignedIn: false, hasName: false);
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      expect(find.byType(DutyTextField), findsNothing);
      await _tap(tester, find.text('로그인하고 친구 되기'));
      space.signIn();
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.byType(DutyTextField), findsOneWidget);
      await _tap(tester, find.text('친구 되기'));
      expect(findText('하은님과 친구가 됐어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('goes nowhere when the login was left', (tester) async {
      final space = await scene(isSignedIn: false);
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      await _tap(tester, find.text('로그인하고 친구 되기'));
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('로그인하고 친구 되기'), findsOneWidget);
      expect(space.takeTold(), isEmpty);
      await closeFriends(tester);
    });

    testWidgets('may be closed, mine, or out of reach', (tester) async {
      final space = await scene();
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, 'none'));
      expect(find.text('닫혔거나 없는 초대예요'), findsOneWidget);
      await _tap(tester, find.text('확인'));

      final made = space.server.answer(
        space.me.id,
        'POST',
        '/v1/friend-links',
        body: {'kind': 'ONE'},
      );
      final mine = Uri.parse((made.$2! as Map)['url'] as String);
      final context = tester.element(find.byType(DutyFriendsView));
      unawaited(ReceivedLinkSheet.show(context, mine.pathSegments.last));
      await tester.pumpAndSettle();
      expect(find.text('내가 만든 초대예요'), findsOneWidget);
      await _tap(tester, find.text('확인'));

      space.line.trouble = 0;
      unawaited(ReceivedLinkSheet.show(context, token));
      await tester.pumpAndSettle();
      expect(find.text('초대를 열지 못했어요'), findsOneWidget);
      space.line.trouble = null;
      await _tap(tester, find.text('다시 열기'));
      expect(find.text('하은님이 근무를 같이 보자고 해요'), findsOneWidget);

      // Somebody else was faster.
      space.asks('김서연', 'POST', '/v1/friend-links/open/$token/accept');
      await _tap(tester, find.text('친구 되기'));
      expect(find.text('닫혔거나 없는 초대예요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('makes nobody a nurse', (tester) async {
      final space = await scene();
      space.duty.store.saveSettings(
        const DutySpaceSettings(role: DutyRole.student),
      );
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      await _tap(tester, find.text('친구 되기'));
      await _tap(tester, find.text('함께에서 보기'));
      expect(find.byType(DutyRoleSheet), findsOneWidget);
      expect(space.duty.store.settings.value.role, DutyRole.student);
      await closeFriends(tester);
    });
  });

  testWidgets('fits large text on a narrow screen', (tester) async {
    final space = await FriendSpace.open(
      pages: _all,
      before: (space) => space.meet('하은').works('2026-12-08', 'D D D D N O O'),
    );
    final token = _tokenFrom(space, '하은', 'ONE');
    await pumpFriends(
      tester,
      size: const Size(320, 640),
      textScale: 2,
      isDark: true,
    );
    await space.service.links.leads('https://www.dutyit.net/f/x');
    final context = tester.element(find.byType(DutyFriendsView));
    for (final show in [
      _sendLink,
      DutyLinkSheet.show,
      (BuildContext context) => ReceivedLinkSheet.show(context, token),
    ]) {
      unawaited(show(context));
      await tester.pumpAndSettle();
      expect(find.byType(ConditionSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
    }
    await closeFriends(tester);
  });
}
