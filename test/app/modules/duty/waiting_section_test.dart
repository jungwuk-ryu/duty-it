import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/first_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/gathering_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_section.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

const _names = ['김서연', '박지우', '이하은', '최민준'];

/// Somebody who waits for their first day, at noon of the 29th of December.
Future<FriendSpace> _open(
  WidgetTester tester, {
  DutyRole? role = DutyRole.waiting,
  List<String> names = _names,
  Map<String, String> starts = const {},
  bool isGathered = true,
  bool isSignedIn = true,
  bool isSilent = false,
  void Function(FriendSpace space)? before,
  Size size = const Size(390, 1600),
  double textScale = 1,
}) async {
  final space = await FriendSpace.open(
    now: '2026-12-29 12:00',
    names: const [],
    ids: '',
    isSignedIn: isSignedIn,
    isSilent: isSilent,
    before: (space) {
      final people = [for (final name in names) space.meet(name)];
      if (isGathered) {
        space.server.gather(
          space.me,
          people,
          starts: {
            for (final MapEntry(key: name, value: day) in starts.entries)
              name == '나' ? space.me : space.people[name]!: day,
          },
        );
      }
      before?.call(space);
    },
  );
  space.duty.store.saveSettings(DutySpaceSettings(role: role));
  await pumpDutyPage(
    tester,
    const Scaffold(body: SingleChildScrollView(child: WaitingSection())),
    size: size,
    textScale: textScale,
    routes: [
      GetPage(name: '/friends', page: () => const FriendListView()),
      GetPage(name: '/login', page: () => const Text('로그인 화면')),
    ],
  );
  return space;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The names on the faces beside a day, from left to right.
List<String> _facesBeside(WidgetTester tester, String day) {
  final row = find.ancestor(of: find.text(day), matching: find.byType(Row));
  return [
    for (final face in tester.widgetList<FriendFace>(
      find.descendant(of: row.first, matching: find.byType(FriendFace)),
    ))
      face.name,
  ];
}

void main() {
  for (final role in [null, DutyRole.student, DutyRole.nurse]) {
    testWidgets('is there for nobody but those who wait ($role)', (
      tester,
    ) async {
      await _open(tester, role: role);
      expect(find.text('첫 근무표를 받았어요'), findsNothing);
      expect(find.byType(FirstDays), findsNothing);
      await closeFriends(tester);
    });
  }

  group('before there is anybody', () {
    testWidgets('a room is opened for those who start together', (
      tester,
    ) async {
      final space = await _open(tester, isGathered: false);
      expect(findText('입사 동기와 먼저 모여 볼까요?'), findsOneWidget);
      expect(find.textContaining('친구 '), findsNothing);
      await _tap(tester, find.text('방 열기'));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '입사 동기',
      );
      await _tap(tester, find.text('방 열기').last);
      expect(space.service.room.room.value!.name, '입사 동기');

      final id = space.service.room.room.value!.id;
      space.asks(
        '김서연',
        'POST',
        '/v1/friend-rooms/open/${space.server.tokenOf(id)}/join',
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('1명과 친구 되기'));
      // There is no page for friends yet, so what comes next is their days.
      await _tap(tester, find.text('누가 언제 시작하는지 보기'));
      expect(space.duty.tabs.opened, [MainViewController.calendar]);
      expect(find.byType(GatheringSheet), findsOneWidget);
      expect(find.byType(FriendRoomSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('a room is opened over a login', (tester) async {
      final space = await _open(tester, isGathered: false, isSignedIn: false);
      await _tap(tester, find.text('방 열기'));
      await _tap(tester, find.text('로그인하고 방 열기'));
      expect(find.text('로그인 화면'), findsOneWidget);
      space.signIn();
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(space.service.room.room.value!.name, '입사 동기');
      expect(find.text('들어오길 기다리고 있어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('a number is looked for once there is an account', (
      tester,
    ) async {
      late int id;
      final space = await _open(
        tester,
        isGathered: false,
        isSignedIn: false,
        before: (space) {
          final room =
              space.asks('김서연', 'POST', '/v1/friend-rooms', {'name': '입사 동기'})!
                  as Map;
          id = room['id'] as int;
        },
      );
      await _tap(tester, find.text('번호 넣기'));
      expect(space.line.asked, isEmpty);
      await tester.enterText(find.byType(TextField), space.server.codeOf(id));
      await tester.pumpAndSettle();
      expect(space.line.asked, isEmpty);
      await _tap(tester, find.text('로그인하고 들어가기'));
      space.signIn();
      Get.back<void>();
      await tester.pumpAndSettle();
      // Whose room it is is looked at before going in.
      expect(findText('김서연님이 열었어요 · 1명'), findsOneWidget);
      await _tap(tester, find.text('들어가기'));
      expect(findText('김서연님이 누르면 모두 친구가 돼요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets(
      'nobody is told to gather before it is known whether they have',
      (tester) async {
        final space = await _open(tester, isSilent: true);
        expect(space.service.book.value.at, isNull);
        expect(findText('입사 동기와 먼저 모여 볼까요?'), findsNothing);
        expect(find.text('첫 근무표를 받았어요'), findsOneWidget);
        space.line.trouble = null;
        await space.service.refresh();
        await tester.pumpAndSettle();
        expect(find.byType(FirstDays), findsOneWidget);
        await closeFriends(tester);
      },
    );
  });

  group('a gathering', () {
    const starts = {
      '김서연': '2027-01-04',
      '박지우': '2027-01-04',
      '이하은': '2027-03-02',
    };

    testWidgets('says who starts when', (tester) async {
      await _open(tester, starts: starts);
      expect(find.text('입사 동기'), findsOneWidget);
      expect(find.text('6일 뒤 시작'), findsOneWidget);
      expect(_facesBeside(tester, '1월 4일'), ['김서연', '박지우']);
      expect(_facesBeside(tester, '3월 2일'), ['이하은']);
      expect(_facesBeside(tester, '아직'), ['나', '최민준']);
      expect(findText('입사 동기와 먼저 모여 볼까요?'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('says of those who began that they did', (tester) async {
      await _open(
        tester,
        starts: {'김서연': '2026-12-21', '박지우': '2026-12-29', '이하은': '2026-12-30'},
      );
      expect(find.text('시작했어요'), findsOneWidget);
      expect(find.text('오늘 시작'), findsOneWidget);
      expect(find.text('내일 시작'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('hears when I start, and that it was a mistake', (
      tester,
    ) async {
      final space = await _open(tester, starts: starts);
      await _tap(tester, find.text('내 시작일 넣기'));
      // Most of the others begin in January.
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(findText('‘입사 동기’ 사람들에게만 보여요'), findsOneWidget);
      await _tap(tester, find.text('4'));
      expect(find.byType(DayPickSheet), findsNothing);
      expect(findText('1월 4일에 시작해요. 같은 날 시작하는 사람이 2명이에요'), findsOneWidget);
      expect(_facesBeside(tester, '1월 4일'), ['나', '김서연', '박지우']);
      expect(
        space.service.book.value.groups.single.startOn,
        dutyDate('2027-01-04'),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // My own face leads there too.
      await _tap(
        tester,
        find.byWidgetPredicate((widget) => widget is FriendFace && widget.isMe),
      );
      await _tap(tester, find.text('아직 몰라요'));
      expect(findText('시작일을 비웠어요'), findsOneWidget);
      expect(_facesBeside(tester, '아직'), ['나', '최민준']);
      expect(space.line.told, hasLength(2));
      await closeFriends(tester);
    });

    testWidgets('keeps what it knew when a day was not saved', (tester) async {
      final space = await _open(tester, starts: starts);
      await _tap(tester, find.text('내 시작일 넣기'));
      space.line.trouble = 500;
      await _tap(tester, find.text('4'));
      expect(findTextContaining('못했어요'), findsOneWidget);
      expect(_facesBeside(tester, '아직'), ['나', '최민준']);
      expect(find.text('내 시작일 넣기'), findsOneWidget);
      space.line.trouble = null;
      await closeFriends(tester);
    });

    testWidgets('counts those there is no room for', (tester) async {
      final many = [for (var i = 1; i <= 12; i++) '김동기$i'];
      await _open(
        tester,
        names: many,
        starts: {for (final name in many) name: '2027-01-04'},
      );
      expect(find.text('12명'), findsOneWidget);
      expect(_facesBeside(tester, '1월 4일'), hasLength(7));
      await _tap(tester, find.text('+5'));
      expect(_facesBeside(tester, '1월 4일'), hasLength(12));
      await closeFriends(tester);
    });

    testWidgets('leads to each of its people', (tester) async {
      await _open(tester, starts: starts);
      await _tap(
        tester,
        find.byWidgetPredicate(
          (widget) => widget is FriendFace && widget.name == '이하은',
        ),
      );
      expect(find.byType(FriendSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('calls in more', (tester) async {
      await _open(tester, starts: starts);
      await _tap(tester, find.text('더 부르기'));
      expect(findText('‘입사 동기’에 더 부르기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is one of several, those with days first', (tester) async {
      await _open(
        tester,
        starts: starts,
        before: (space) => space.server.gather(space.me, [
          space.people['김서연']!,
        ], name: '학교 친구'),
      );
      expect(
        tester.getTopLeft(find.text('입사 동기')).dy,
        lessThan(tester.getTopLeft(find.text('학교 친구')).dy),
      );
      await closeFriends(tester);
    });

    testWidgets('fits large text on a narrow screen', (tester) async {
      await _open(
        tester,
        starts: starts,
        size: const Size(320, 3200),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('내 시작일 넣기'));
      expect(tester.takeException(), isNull);
      await closeFriends(tester);
    });
  });

  testWidgets('who asks to be a friend is answered here', (tester) async {
    final space = await _open(
      tester,
      before: (space) => space.server.request(space.meet('하은'), space.me),
    );
    expect(findTextContaining('하은님'), findsWidgets);
    await _tap(tester, find.text('친구 받기'));
    expect(space.server.areFriends(space.me, space.people['하은']!), isTrue);
    await closeFriends(tester);
  });

  testWidgets('everybody is found behind a row', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('친구 4명'));
    expect(find.byType(FriendListView), findsOneWidget);
    await closeFriends(tester);
  });

  testWidgets('the first roster makes it the calendar of a nurse', (
    tester,
  ) async {
    final space = await _open(tester);
    await _tap(tester, find.text('첫 근무표를 받았어요'));
    expect(space.duty.store.settings.value.role, DutyRole.nurse);
    expect(find.text('첫 근무표를 받았어요'), findsNothing);
    await closeFriends(tester);
  });
}
