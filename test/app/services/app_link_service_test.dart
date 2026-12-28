import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/blocked_people_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/invitation_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/friend_space.dart';

void main() {
  tearDown(Get.reset);

  test('holds what came before the main screen', () async {
    final opened = <AppLink>[];
    final service = AppLinkService(open: (link) async => opened.add(link))
      ..open(const FriendPageLink(1))
      ..open(const InviteLink('abcdefgh'));
    expect(opened, isEmpty);
    // The last one is what the person tapped last.
    service.markNavigationReady();
    expect(opened, const [InviteLink('abcdefgh')]);
    service
      ..markNavigationReady()
      ..open(const FriendsLink());
    expect(opened, const [InviteLink('abcdefgh'), FriendsLink()]);
  });

  group('in the app', () {
    late FriendSpace space;

    Future<void> open(WidgetTester tester, AppLink link) async {
      AppLinkService.ensureRegistered()
        ..markNavigationReady()
        ..open(link);
      await tester.pumpAndSettle();
    }

    Future<void> start(
      WidgetTester tester, {
      void Function(FriendSpace space)? before,
    }) async {
      space = await FriendSpace.open(before: before);
      await pumpFriends(tester);
    }

    testWidgets('a friend is shown over the tab about all', (tester) async {
      await start(tester);
      space.duty.space.friends.open(FriendScope.favorites);
      await open(tester, FriendPageLink(space.numbers['김서연']!));
      expect(space.duty.tabs.opened, [MainViewController.dutyFriends]);
      expect(space.duty.space.friends.scope.value, FriendScope.everyone);
      expect(find.byType(FriendSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('somebody who became a friend just now is waited for', (
      tester,
    ) async {
      await start(tester);
      final id = space.server.connect(space.me, space.meet('하은'));
      await open(tester, FriendPageLink(id));
      expect(find.text('하은'), findsWidgets);
      expect(find.byType(FriendSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('somebody who is no friend any more is not', (tester) async {
      await start(tester);
      await open(tester, const FriendPageLink(9999));
      expect(space.duty.tabs.opened, [MainViewController.dutyFriends]);
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('a day is opened by who asked whom', (tester) async {
      Object meetup(int friendId) => {
        'friendIds': [friendId],
        'settled': false,
        'freeFromMinute': null,
        'freeUntilMinute': null,
      };
      await start(
        tester,
        before: (space) {
          space.asks(
            '김서연',
            'PUT',
            '/v1/meetups/2026-12-13',
            meetup(space.numberFor('김서연')),
          );
          space.server.answer(
            space.me.id,
            'PUT',
            '/v1/meetups/2026-12-13',
            body: meetup(space.numbers['박지우']!),
          );
        },
      );
      final day = DateTime.utc(2026, 12, 13);
      await open(tester, MeetupLink(day));
      expect(find.byType(InvitationSheet), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      await open(tester, MeetupLink(day, isMine: true));
      expect(find.byType(MeetupSheet), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      // Called off meanwhile.
      await open(tester, MeetupLink(DateTime.utc(2026, 12, 14)));
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('nothing opens over what was gone on to', (tester) async {
      await start(tester);
      final id = space.server.connect(space.me, space.meet('하은'));
      space.line.trouble = null;
      AppLinkService.ensureRegistered()
        ..markNavigationReady()
        ..open(FriendPageLink(id));
      // The answer is not here yet.
      Get.find<MainViewController>().changeTab(MainViewController.dutyRecords);
      await tester.pumpAndSettle();
      expect(find.byType(FriendSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('somebody without a page for friends says where they stand', (
      tester,
    ) async {
      await start(tester);
      space.duty.store.saveSettings(
        const DutySpaceSettings(role: DutyRole.student),
      );
      await open(tester, const FriendsLink());
      expect(space.duty.tabs.opened, isEmpty);
      expect(find.byType(DutyRoleSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('the others open what they name', (tester) async {
      await start(tester);
      for (final (link, sheet) in [
        (const BlockedPeopleLink(), BlockedPeopleSheet),
        (const InviteLink('abcdefgh'), ReceivedLinkSheet),
        (const RoomLink('abcdefgh'), FriendRoomSheet),
      ]) {
        await open(tester, link);
        expect(find.byType(sheet), findsOneWidget, reason: '$link');
        Navigator.of(tester.element(find.byType(sheet))).pop();
        await tester.pumpAndSettle();
      }
      await closeFriends(tester);
    });
  });
}
