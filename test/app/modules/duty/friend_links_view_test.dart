import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/send_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/friend_space.dart';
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

/// What was shared, and what was copied.
class _Phone {
  _Phone(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger
      ..setMockMethodCallHandler(_sharing, (call) async {
        shared.add((call.arguments as Map)['text'] as String);
        return takes ? 'com.example.chat' : '';
      })
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(_sharing, null)
        ..setMockMethodCallHandler(SystemChannels.platform, null);
    });
  }

  static const _sharing = MethodChannel('dev.fluttercommunity.plus/share');

  final shared = <String>[];
  final copied = <String>[];

  /// Whether an app is picked in the share sheet.
  bool takes = true;
}

/// Has [name] make a link, and gives what stands at its end.
String _tokenFrom(FriendSpace space, String name, String kind) {
  final link = space.asks(name, 'POST', '/v1/friend-links', {'kind': kind});
  return Uri.parse((link! as Map)['url'] as String).pathSegments.last;
}

void main() {
  group('adding a friend', () {
    testWidgets('has no code or link before the website has a page', (
      tester,
    ) async {
      final space = await FriendSpace.open();
      await _open(tester, AddFriendSheet.show);
      expect(find.text('번호 불러주기'), findsOneWidget);
      expect(find.byType(QrView), findsNothing);
      expect(find.text('링크 보내기'), findsNothing);
      expect(space.takeTold(), hasLength(2));
      // And the server is not asked again and again for nothing.
      await tester.pump(const Duration(seconds: 13));
      expect(space.line.asked, isEmpty);
      await closeFriends(tester);
    });

    testWidgets('sees who scanned my code', (tester) async {
      final space = await FriendSpace.open(
        pages: _all,
        before: (space) => space.meet('하은').works('2026-12-08', 'O O O'),
      );
      await _open(tester, AddFriendSheet.show);
      final code = tester.widget<QrView>(find.byType(QrView));
      expect(code.text, startsWith('https://www.dutyit.net/f/'));
      expect(
        find.descendant(
          of: find.byType(AddFriendSheet),
          matching: find.text('나'),
        ),
        findsNWidgets(2), // Under the code, and in the row that changes it.
      );

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byType(FriendsMade), findsNothing);
      final token = Uri.parse(code.text).pathSegments.last;
      space.asks('하은', 'POST', '/v1/friend-links/open/$token/accept');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(findText('하은님과 친구가 됐어요'), findsOneWidget);
      expect(space.service.book.value.friends, hasLength(3));

      await _tap(tester, find.text('함께에서 보기'));
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('leads on to every other way', (tester) async {
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, AddFriendSheet.show);
      for (final (row, sheet) in [
        ('번호 불러주기', FriendRoomSheet),
        ('불러준 번호 넣기', FriendRoomSheet),
        ('링크 보내기', SendLinkSheet),
      ]) {
        await _tap(tester, find.text(row));
        expect(find.byType(sheet), findsOneWidget, reason: row);
        expect(find.byType(AddFriendSheet), findsNothing);
        expect(tester.takeException(), isNull);
        final context = tester.element(find.byType(DutyFriendsView));
        Navigator.of(context).pop();
        await tester.pumpAndSettle();
        unawaited(AddFriendSheet.show(context));
        await tester.pumpAndSettle();
      }

      // A room that is over stands in nobody's way.
      await space.service.room.open('입사 동기');
      space.duty.now = space.duty.now.add(const Duration(minutes: 11));
      await space.service.room.look();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('번호 불러주기'));
      expect(tester.takeException(), isNull);
      expect(find.text('여럿이 한꺼번에'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('changes the code while the sheet stays open', (tester) async {
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, AddFriendSheet.show);
      String code() => tester.widget<QrView>(find.byType(QrView)).text;
      final first = code();
      space.duty.now = space.duty.now.add(const Duration(minutes: 6));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(code(), isNot(first));
      await closeFriends(tester);
    });
  });

  group('sending a link', () {
    testWidgets('gives each person one of their own', (tester) async {
      final phone = _Phone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, SendLinkSheet.show);
      expect(find.text('나님이 근무를 같이 보자고 해요'), findsOneWidget);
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
      final phone = _Phone(tester)..takes = false;
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, SendLinkSheet.show);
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
      final phone = _Phone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, SendLinkSheet.show);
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
      final phone = _Phone(tester);
      final space = await FriendSpace.open(pages: _all);
      await _open(tester, SendLinkSheet.show);
      space.line.trouble = 0;
      await _tap(tester, find.text('링크 복사'));
      expect(find.text('링크를 만들지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(phone.copied, isEmpty);
      await closeFriends(tester);
    });
  });

  group('my roster on the web', () {
    testWidgets('is opened, changed and closed', (tester) async {
      final phone = _Phone(tester);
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
      expect(find.text('링크로 보는 사람'), findsNothing);
      await space.service.links.leads('https://www.dutyit.net/f/x');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('링크로 보는 사람'));
      expect(find.byType(DutyLinkSheet), findsOneWidget);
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

    testWidgets('makes friends and shows the next day off together', (
      tester,
    ) async {
      final space = await scene();
      final token = _tokenFrom(space, '하은', 'ONE');
      await _open(tester, (context) => ReceivedLinkSheet.show(context, token));
      expect(find.text('하은님이 근무를 같이 보자고 해요'), findsOneWidget);
      expect(find.text('같이 쉬는 날'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ReceivedLinkSheet),
          matching: findText('12월 13일 (일) 종일'),
        ),
        findsOneWidget,
      );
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
      expect(find.text('하은님이 확인하면 친구가 돼요'), findsOneWidget);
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
      expect(find.text('닫혔거나 없는 링크예요'), findsOneWidget);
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
      expect(find.text('내가 만든 링크예요'), findsOneWidget);
      await _tap(tester, find.text('확인'));

      space.line.trouble = 0;
      unawaited(ReceivedLinkSheet.show(context, token));
      await tester.pumpAndSettle();
      expect(find.text('링크를 열지 못했어요'), findsOneWidget);
      space.line.trouble = null;
      await _tap(tester, find.text('다시 열기'));
      expect(find.text('하은님이 근무를 같이 보자고 해요'), findsOneWidget);

      // Somebody else was faster.
      space.asks('김서연', 'POST', '/v1/friend-links/open/$token/accept');
      await _tap(tester, find.text('친구 되기'));
      expect(find.text('닫혔거나 없는 링크예요'), findsOneWidget);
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

  group('a room', () {
    testWidgets('has a code to scan beside its number', (tester) async {
      await FriendSpace.open(pages: _all);
      await _open(tester, FriendRoomSheet.show);
      await _tap(tester, find.text('방 열기').last);
      expect(find.byType(QrView), findsNothing);
      await _tap(tester, find.text('QR로 보기'));
      expect(
        tester.widget<QrView>(find.byType(QrView)).text,
        startsWith('https://www.dutyit.net/r/'),
      );
      await _tap(tester, find.text('번호로 보기'));
      expect(find.byType(QrView), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('has only its number while the website has no page', (
      tester,
    ) async {
      await FriendSpace.open();
      await _open(tester, FriendRoomSheet.show);
      await _tap(tester, find.text('방 열기').last);
      expect(find.text('방 번호'), findsOneWidget);
      expect(find.text('QR로 보기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('is gone into over a login', (tester) async {
      final space = await FriendSpace.open(
        isSignedIn: false,
        before: (space) => space.meet('하은'),
      );
      final room =
          space.asks('하은', 'POST', '/v1/friend-rooms', {'name': '입사 동기'})!
              as Map;
      final token = Uri.parse(room['url'] as String).pathSegments.last;
      await _open(
        tester,
        (context) => FriendRoomSheet.show(context, token: token),
      );
      expect(find.text('‘입사 동기’ 방'), findsOneWidget);
      await _tap(tester, find.text('로그인하고 들어가기'));
      space.signIn();
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('방에서 나가기'), findsOneWidget);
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
      AddFriendSheet.show,
      SendLinkSheet.show,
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
