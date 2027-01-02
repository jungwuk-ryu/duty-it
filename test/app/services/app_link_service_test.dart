import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/blocked_people_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/invitation_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_join_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_month_section.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_page.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_helper_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_requests_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/candidacy_space.dart';
import '../../helpers/duty_rosters.dart';
import '../../helpers/duty_space.dart';
import '../../helpers/fake_wake_phone.dart';
import '../../helpers/friend_space.dart';
import '../../helpers/ward_space.dart';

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

  test('keeps an invitation for somebody who is new to the app', () async {
    final opened = <AppLink>[];
    final service = AppLinkService(open: (link) async => opened.add(link))
      ..open(const InviteLink('abcdefgh'))
      ..keepInvitations()
      ..markNavigationReady();
    expect(opened, isEmpty);
    expect(service.invitation.value, const InviteLink('abcdefgh'));

    // An alarm is not one, and opens as ever. Of invitations the last counts.
    service
      ..open(const WakeRequestsLink())
      ..open(const WardInviteLink('ijklmnop'));
    expect(opened, const [WakeRequestsLink()]);

    service.openInvitation();
    expect(opened, const [WakeRequestsLink(), WardInviteLink('ijklmnop')]);
    expect(service.invitation.value, isNull);
    service
      ..openInvitation()
      ..open(const RoomLink('abcdefgh'));
    expect(opened.skip(2), const [RoomLink('abcdefgh')]);
  });

  group('an application', () {
    final posting = postingOf(7, '가나대학교병원');

    Future<void> open(WidgetTester tester, DutySpaceFixture duty) async {
      PushNavigationService.ensureRegistered().markNavigationReady();
      await pumpDutyPage(
        tester,
        const Scaffold(),
        routes: [
          GetPage<void>(
            name: Routes.JOB_DETAIL,
            page: () => const Scaffold(body: Text('공고 화면')),
          ),
        ],
      );
      AppLinkService.ensureRegistered()
        ..markNavigationReady()
        ..open(const CandidacyLink(7));
      await tester.pumpAndSettle();
    }

    testWidgets('is shown over the calendar', (tester) async {
      final duty = await openCandidacies(tester, applied: [posting]);
      await open(tester, duty);
      expect(duty.tabs.opened, [MainViewController.calendar]);
      expect(find.byType(CandidacySheet), findsOneWidget);
      closeDutySpace();
    });

    testWidgets('leads to the posting once it is off the list', (tester) async {
      final duty = await openCandidacies(tester, applied: [posting]);
      duty.book.remove(7);
      await open(tester, duty);
      expect(find.byType(CandidacySheet), findsNothing);
      expect(find.text('공고 화면'), findsOneWidget);
      closeDutySpace();
    });
  });

  group('the alarms', () {
    Future<DutySpaceFixture> open(
      WidgetTester tester,
      FakeWakePhone on, {
      Future<void>? answer,
    }) async {
      final duty = await DutySpaceFixture.open(
        now: '2026-12-08 12:00',
        first: '2026-12-01',
        ids: 'D D D E E O O N N N O O D D D',
        wake: on,
      );
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      await pumpDutyPage(tester, const Scaffold());
      if (answer != null) {
        // The app has just started, and is about to ask how the phone is.
        duty.wake.phone.value = null;
        on.isBusy = answer;
        unawaited(duty.wake.handIn());
      }
      AppLinkService.ensureRegistered()
        ..markNavigationReady()
        ..open(const WakeAlarmsLink());
      await tester.pumpAndSettle();
      return duty;
    }

    testWidgets('are looked over on the phone that rings', (tester) async {
      final duty = await open(tester, FakeWakePhone());
      expect(duty.tabs.opened, [MainViewController.calendar]);
      expect(find.byType(WakeCheckSheet), findsOneWidget);
      closeDutySpace();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('are looked over once the phone has told how it is', (
      tester,
    ) async {
      final answer = Completer<void>();
      await open(tester, FakeWakePhone(), answer: answer.future);
      expect(find.byType(WakeCheckSheet), findsNothing);
      answer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(WakeCheckSheet), findsOneWidget);
      closeDutySpace();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('are only times on a tablet', (tester) async {
      await open(tester, FakeWakePhone()..isTablet = true);
      expect(find.byType(WakeSheet), findsOneWidget);
      closeDutySpace();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('are not there on an old iPhone', (tester) async {
      final duty = await open(tester, FakeWakePhone(canRing: false));
      expect(find.byType(WakeSheet), findsOneWidget);
      closeDutySpace();
      await tester.pumpWidget(const SizedBox());
      expect(duty.tabs.opened, [MainViewController.calendar]);
    });
  });

  group('who wakes whom', () {
    Future<FriendSpace> open(
      WidgetTester tester,
      AppLink link, {
      bool isKnown = true,
    }) async {
      final space = await FriendSpace.open(
        before: (space) {
          if (!isKnown) space.server.wake = null;
          space.server.wake?.ask(space.people['김서연']!, space.me);
        },
      );
      await pumpFriends(tester);
      AppLinkService.ensureRegistered()
        ..markNavigationReady()
        ..open(link);
      await tester.pumpAndSettle();
      return space;
    }

    testWidgets('is shown over whatever is on the screen', (tester) async {
      final space = await open(tester, const WakeRequestsLink());
      expect(find.byType(WakeRequestsSheet), findsOneWidget);
      expect(space.duty.tabs.opened, isEmpty);

      // A second push brings no second one.
      AppLinkService.ensureRegistered().open(const WakeRequestsLink());
      await tester.pumpAndSettle();
      expect(find.byType(WakeRequestsSheet), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();

      AppLinkService.ensureRegistered().open(const WakeHelperLink());
      await tester.pumpAndSettle();
      expect(find.byType(WakeHelperSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('waits for a server that did not know it before', (
      tester,
    ) async {
      final space = await open(tester, const WakeRequestsLink());
      Get.back<void>();
      await tester.pumpAndSettle();
      space.duty.help.isOffered.value = false;
      space.duty.now = dutyTime('2026-12-08 13:00');
      AppLinkService.ensureRegistered().open(const WakeRequestsLink());
      await tester.pumpAndSettle();
      expect(find.byType(WakeRequestsSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is nowhere with a server that knows nothing of it', (
      tester,
    ) async {
      await open(tester, const WakeRequestsLink(), isKnown: false);
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });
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

    testWidgets('whoever waits for their first day has a list of friends', (
      tester,
    ) async {
      await start(tester);
      space.duty.store.saveSettings(
        const DutySpaceSettings(role: DutyRole.waiting),
      );
      space.server.request(space.meet('하은'), space.me);
      await open(tester, const FriendsLink());
      expect(space.duty.tabs.opened, isEmpty);
      expect(find.byType(DutyRoleSheet), findsNothing);
      expect(find.byType(FriendListView), findsOneWidget);
      // Nowhere else is there a place for an answer.
      expect(find.text('친구 받기'), findsOneWidget);
      await closeFriends(tester);
    });

    group('the ward', () {
      late WardSpace space;

      /// Small enough for the month to be further down.
      Future<void> start(
        WidgetTester tester, {
        bool isIn = true,
        int friends = 2,
      }) async {
        space = await WardSpace.open(isIn: isIn, friends: friends);
        await pumpWard(
          tester,
          space,
          size: const Size(390, 800),
          opensWard: false,
        );
      }

      Finder month(String title) => find.text(title).hitTestable();

      testWidgets('is shown whatever was looked at before', (tester) async {
        await start(tester);
        expect(find.byType(WardPage), findsNothing);
        await open(tester, const WardLink());
        expect(space.duty.tabs.opened, [MainViewController.dutyFriends]);
        expect(find.byType(WardPage), findsOneWidget);
        expect(find.text('오늘 일하는 사람').hitTestable(), findsOneWidget);
        expect(month('12월 근무표'), findsNothing);
        await closeFriends(tester);
      });

      testWidgets('comes with the month that was put in', (tester) async {
        await start(tester);
        space.wards.upload(
          space.ward,
          space.people['박지수']!,
          '2027-01',
          WardSpace.rows,
        );
        await open(tester, WardLink(month: DateTime.utc(2027)));
        expect(month('1월 근무표'), findsOneWidget);
        expect(
          tester.getTopLeft(find.byType(WardMonthSection)).dy,
          lessThan(200),
        );
        // It is not gone back to once somebody looks elsewhere.
        await tester.drag(find.byType(WardMonthSection), const Offset(0, 900));
        await tester.pumpAndSettle();
        await space.service.refresh();
        await tester.pumpAndSettle();
        expect(month('1월 근무표'), findsNothing);
        await closeFriends(tester);
      });

      testWidgets('is the one of several that it is about', (tester) async {
        await start(tester);
        // Somebody let me in, which the phone has yet to hear of.
        final icu = space.wards.open(space.people['윤채원']!, name: '중환자실');
        final me = space.wards.enter(icu, space.me).id;
        await open(tester, WardLink(me: me));
        expect(space.keeper.ward!.name, '중환자실');
        expect(find.byType(WardPage), findsOneWidget);
        await open(tester, WardLink(me: space.numberOf(WardSpace.myName)));
        expect(space.keeper.ward!.name, '72병동');
        // One that is not mine any more leaves the others.
        await open(tester, const WardLink(me: 999));
        expect(find.byType(WardPage), findsOneWidget);
        await closeFriends(tester);
      });

      testWidgets('is waited for by whoever came in just now', (tester) async {
        await start(tester, isIn: false);
        space.wards.enter(space.ward, space.me, name: WardSpace.myName);
        await open(tester, const WardLink());
        expect(find.byType(WardPage), findsOneWidget);
        await closeFriends(tester);
      });

      testWidgets('that I am not in any more is not', (tester) async {
        await start(tester, isIn: false);
        await open(tester, WardLink(month: DateTime.utc(2026, 12)));
        expect(space.duty.tabs.opened, [MainViewController.dutyFriends]);
        expect(find.byType(WardPage), findsNothing);
        expect(find.text('전체 2'), findsOneWidget);
        await closeFriends(tester);
      });

      testWidgets('lets in whoever has a link to it', (tester) async {
        await start(tester, isIn: false);
        await open(tester, WardInviteLink(space.ward.token));
        expect(find.byType(WardJoinSheet), findsOneWidget);
        expect(find.text('72병동에 초대받았어요'), findsOneWidget);
        await closeFriends(tester);
      });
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
