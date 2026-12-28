import 'package:duty_it/app/modules/duty/models/upload_visit.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/roster_table.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_board.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_door.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_member_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_page.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/friend_space.dart' show closeFriends;
import '../../../helpers/shown_text.dart';
import '../../../helpers/ward_space.dart';

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Everybody on the board, shift by shift: `나이트: 나, 윤채원`.
List<String> _shifts(WidgetTester tester) {
  final board = find.byType(WardBoard);
  final names = <String, double>{};
  for (final name in ['데이', '이브닝', '나이트', '쉬어요', '교육']) {
    final title = find.descendant(of: board, matching: find.text(name));
    if (title.evaluate().isNotEmpty) names[name] = tester.getTopLeft(title).dy;
  }
  final rows = {for (final name in names.keys) name: <String>[]};
  for (final pill
      in find
          .descendant(of: board, matching: find.byType(WardPill))
          .evaluate()) {
    final top = tester.getTopLeft(find.byWidget(pill.widget)).dy;
    // The nearest heading that does not begin well below it.
    final of = names.entries
        .where((it) => it.value <= top + 20)
        .reduce((a, b) => a.value > b.value ? a : b);
    rows[of.key]!.add((pill.widget as WardPill).name);
  }
  return [
    for (final MapEntry(key: name, value: people) in rows.entries)
      '$name: ${people.join(', ')}',
  ];
}

void main() {
  group('the ward', () {
    testWidgets('is what somebody without friends sees first', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space, opensWard: false);
      expect(find.byType(WardPage), findsOneWidget);
      expect(find.text('72병동 10'), findsOneWidget);
      expect(find.text('친구'), findsOneWidget);
      expect(find.text('72병동'), findsOneWidget);
      expect(find.text('가나대학교병원'), findsOneWidget);
      expect(findText('10명이 들어왔어요'), findsOneWidget);
      expect(findText('2명은 아직이에요'), findsOneWidget);
      // There is no group to be made of nobody.
      expect(find.text('그룹'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('stands beside the friends of whoever has some', (
      tester,
    ) async {
      final space = await WardSpace.open(friends: 2);
      await pumpWard(tester, space, opensWard: false);
      expect(find.byType(WardPage), findsNothing);
      await _tap(tester, find.text('72병동 10'));
      expect(find.byType(WardPage), findsOneWidget);
      await _tap(tester, find.text('전체 2'));
      expect(find.byType(WardPage), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('is not there where the server has none', (tester) async {
      final space = await WardSpace.open(
        isIn: false,
        friends: 2,
        before: (space) => space.server.wards = null,
      );
      await pumpWard(tester, space, opensWard: false);
      expect(find.byType(WardDoor), findsNothing);
      await _tap(tester, find.text('그룹'));
      // It makes a group of friends without asking which kind.
      expect(find.text('새 그룹'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('says until when it was so without the server', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      expect(findTextContaining('까지 받은 거예요'), findsNothing);
      space.line.trouble = 0;
      await space.service.refresh();
      await tester.pumpAndSettle();
      expect(findText('병동 근무표는 12:00까지 받은 거예요'), findsOneWidget);
      expect(find.byType(WardBoard), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('the board', () {
    testWidgets('says who works when, and with whom I do', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      expect(find.text('오늘 누가 일해요'), findsOneWidget);
      expect(find.text('12/8 (화)'), findsOneWidget);
      expect(findText('윤채원 · 배○은님과 함께 나이트예요'), findsOneWidget);
      expect(_shifts(tester), [
        '데이: 임은아, 신○진',
        '이브닝: 강예린, 최서진, 이하은',
        '나이트: 나, 윤채원, 배○은',
        '쉬어요: 박지수, 오지안, 한소희, 정예린',
      ]);
      expect(find.text('지금'), findsOneWidget);
      expect(find.text('07–15시 · 2명'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('goes from day to day', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      await _tap(tester, find.byTooltip('다음 날 보기').first);
      expect(find.text('내일 누가 일해요'), findsOneWidget);
      expect(findText('나는 쉬는 날이에요'), findsOneWidget);
      expect(find.text('지금'), findsNothing);
      await _tap(tester, find.byTooltip('다음 날 보기').first);
      expect(find.text('누가 일해요'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await _tap(tester, find.byTooltip('전날 보기'));
      }
      expect(find.text('누가 일했어요'), findsOneWidget);
      expect(find.text('12/7 (월)'), findsOneWidget);
      await _tap(tester, find.byTooltip('다음 날 보기').first);
      expect(find.text('오늘 누가 일해요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('has what I change in my calendar at once', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      space.duty.store.setDuties({dutyDate('2026-12-08'): 'sk'});
      await tester.pumpAndSettle();
      // The others learn no more than that I am off.
      expect(_shifts(tester).last, '쉬어요: 나, 박지수, 오지안, 한소희, 정예린');
      expect(findText('나는 쉬는 날이에요'), findsOneWidget);
      expect(find.text('병가'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('has the shift of last night until the morning', (
      tester,
    ) async {
      final space = await WardSpace.open(now: '2026-12-09 03:00');
      await pumpWard(tester, space);
      expect(find.text('지금 누가 일해요'), findsOneWidget);
      expect(find.text('12/8 (화)'), findsOneWidget);
      expect(findText('윤채원 · 배○은님과 함께 나이트예요'), findsOneWidget);
      expect(find.text('지금'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('leads to the month of whoever is tapped', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      Finder pill(String name) => find.descendant(
        of: find.byType(WardBoard),
        matching: find.widgetWithText(WardPill, name),
      );
      // Whoever did not come in has no page, nor do I.
      await _tap(tester, pill('배○은'));
      await _tap(tester, pill('나'));
      expect(find.byType(WardMemberSheet), findsNothing);
      await _tap(tester, pill('윤채원'));
      expect(find.byType(WardMemberSheet), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('the month', () {
    testWidgets('has a line for everybody, from yesterday on', (tester) async {
      final handle = tester.ensureSemantics();
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      expect(find.text('12월 근무표'), findsOneWidget);
      expect(find.byType(RosterName), findsNWidgets(12));
      expect(find.bySemanticsLabel('나, 12월 8일 나이트'), findsOneWidget);
      expect(
        find.bySemanticsLabel('배○은, 아직 안 들어왔어요, 12월 8일 나이트'),
        findsNWidgets(1),
      );
      expect(findText('12월 8일에 박지수님이 올렸어요'), findsOneWidget);
      expect(findTextContaining('이름을 가린 사람은 아직 안 들어왔어요'), findsOneWidget);
      final table = tester.state<RosterTableState>(find.byType(RosterTable));
      expect(table.widget.firstDay, 7);

      await _tap(
        tester,
        find.descendant(
          of: find.byType(RosterTable),
          matching: find.text('임은아'),
        ),
      );
      expect(find.byType(WardMemberSheet), findsOneWidget);
      handle.dispose();
      await closeFriends(tester);
    });

    testWidgets('shows some of many at first', (tester) async {
      final space = await WardSpace.open(
        before: (space) => space.wards.upload(space.ward, space.me, '2026-12', {
          ...WardSpace.rows,
          for (final name in ['가온', '나래', '다솜', '라온'])
            '김$name': WardSpace.rows.values.first,
        }),
      );
      await pumpWard(tester, space);
      expect(find.byType(RosterName), findsNWidgets(12));
      expect(findText('12월 8일에 내가 올렸어요'), findsOneWidget);
      await _tap(tester, find.text('16명 모두 보기'));
      expect(find.byType(RosterName), findsNWidgets(16));
      expect(find.text('16명 모두 보기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('without a roster says so, and how it comes', (tester) async {
      final space = await WardSpace.open();
      final visits = <UploadVisit>[];
      await pumpWard(
        tester,
        space,
        routes: [
          GetPage(
            name: '/ward-upload',
            page: () {
              visits.add(Get.arguments as UploadVisit);
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    visits.last.uploaded = DateTime.utc(2027);
                    Get.back<void>();
                  },
                  child: const Text('올렸다 치기'),
                ),
              );
            },
          ),
        ],
      );
      await _tap(tester, find.byTooltip('다음 달 보기'));
      expect(find.text('1월 근무표'), findsOneWidget);
      expect(findText('1월 근무표는 아직 안 올라왔어요'), findsOneWidget);
      await _tap(tester, find.byTooltip('지난달 보기'));
      expect(findText('1월 근무표는 아직 안 올라왔어요'), findsNothing);

      await _tap(tester, find.byTooltip('다음 달 보기'));
      await _tap(tester, find.text('사진으로 올리기'));
      expect(visits.single.month, DateTime.utc(2027));
      await tester.tap(find.text('올렸다 치기'));
      await tester.pumpAndSettle();
      expect(find.text('1월 근무표를 올렸어요'), findsOneWidget);
      // There are others here already.
      expect(find.text('초대하기'), findsNothing);
      expect(space.duty.space.friends.wardMonth.value, DateTime.utc(2027));
      await closeFriends(tester);
    });

    testWidgets('asks for the next one when it is time for it', (tester) async {
      final space = await WardSpace.open(now: '2026-12-15 12:00');
      await pumpWard(tester, space);
      expect(find.text('12월 근무표'), findsOneWidget);
      expect(findText('1월 근무표는 아직 안 올라왔어요'), findsOneWidget);
      expect(find.text('사진으로 올리기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('leaves it to those who may', (tester) async {
      final space = await WardSpace.open(
        now: '2026-12-15 12:00',
        before: (space) => space.ward.isOpenToUploads = false,
      );
      await pumpWard(tester, space);
      expect(find.text('사진으로 올리기'), findsNothing);
      expect(findText('강예린님이나 맡은 사람이 올리면 여기에 나와요'), findsOneWidget);
      expect(find.byTooltip('12월 근무표 바꾸기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('that does not come can be asked for again', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      space.line
        ..trouble = 0
        ..troubledAt = 'GET /v1/ward/rosters/2027-01';
      await _tap(tester, find.byTooltip('다음 달 보기'));
      expect(findText('1월 근무표를 불러오지 못했어요.'), findsOneWidget);
      space.line.trouble = null;
      await _tap(tester, find.text('다시 시도'));
      expect(findText('1월 근무표는 아직 안 올라왔어요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('the first roster', () {
    testWidgets('is what a new ward waits for', (tester) async {
      final space = await WardSpace.open(
        isMine: true,
        inside: 1,
        hasRoster: false,
        ids: '',
      );
      final visits = <UploadVisit>[];
      await pumpWard(
        tester,
        space,
        routes: [
          GetPage(
            name: '/ward-upload',
            page: () {
              visits.add(Get.arguments as UploadVisit);
              return const Scaffold(body: Text('올리기 화면'));
            },
          ),
        ],
      );
      expect(findText('아직 나 혼자예요'), findsOneWidget);
      expect(findText('같이 일하는 사람을 불러 보세요'), findsOneWidget);
      expect(find.byType(WardBoard), findsNothing);
      expect(find.text('근무표가 아직 없어요'), findsOneWidget);
      await _tap(tester, find.text('근무표 올리기'));
      expect(find.text('올리기 화면'), findsOneWidget);

      // It is said to whom it is of use once it is in.
      visits.single.uploaded = DateTime.utc(2026, 12);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('12월 근무표를 올렸어요'), findsOneWidget);
      await tester.tap(find.text('초대하기'));
      await tester.pumpAndSettle();
      expect(find.text('72병동에 초대하기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is left to others where I may not', (tester) async {
      final space = await WardSpace.open(
        hasRoster: false,
        ids: '',
        before: (space) => space.ward.isOpenToUploads = false,
      );
      await pumpWard(tester, space);
      expect(find.text('근무표 올리기'), findsNothing);
      expect(findText('강예린님이나 맡은 사람이 올리면 여기에 나와요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is not needed where people wrote their own', (tester) async {
      final space = await WardSpace.open(
        hasRoster: false,
        before: (space) => space.people['강예린']!.works('2026-12-08', 'N N O O'),
      );
      await pumpWard(tester, space);
      expect(find.text('근무표가 아직 없어요'), findsNothing);
      expect(_shifts(tester), contains('나이트: 나, 강예린'));
      // Whether anybody else is there nobody knows.
      expect(findTextContaining('혼자'), findsNothing);
      expect(findText('8명은 이날 근무가 아직 없어요.'), findsOneWidget);
      expect(findText('12월 근무표는 아직 안 올라왔어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('that was read but not put in can be gone on with', (
      tester,
    ) async {
      final space = await WardSpace.open(now: '2026-12-15 12:00');
      final visits = <UploadVisit>[];
      await pumpWard(
        tester,
        space,
        routes: [
          GetPage(
            name: '/ward-upload',
            page: () {
              visits.add(Get.arguments as UploadVisit);
              return const Scaffold(body: Text('올리기 화면'));
            },
          ),
        ],
      );
      await _tap(tester, find.text('사진으로 올리기'));
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('이어하기'), findsNothing);
      await closeFriends(tester);
      expect(visits.single.left, isNull);
    });
  });

  group('days that differ from my calendar', () {
    // The 10th and the 12th are my own, the roster has N O for them.
    final mine = WardSpace.rows[WardSpace.myName]!.split(' ')
      ..[9] = 'D'
      ..[11] = 'E';

    Future<WardSpace> open(WidgetTester tester) async {
      final space = await WardSpace.open(
        before: (space) {
          space.me.works('2026-12-01', mine.join(' '));
        },
        ids: mine.join(' '),
      );
      await pumpWard(tester, space);
      return space;
    }

    testWidgets('are told, and one is taken over', (tester) async {
      final space = await open(tester);
      expect(find.text('근무표와 다른 날이 2일 있어요'), findsOneWidget);
      expect(findText('12월 10, 12일은 내 달력에 적힌 그대로 뒀어요.'), findsOneWidget);
      await _tap(tester, find.text('견줘 보기'));
      expect(find.text('데이 → 오프'), findsOneWidget);
      expect(find.text('이브닝 → 데이'), findsOneWidget);
      expect(find.text('2일 근무표대로 바꾸기'), findsOneWidget);
      await _tap(tester, find.text('이브닝 → 데이'));
      await _tap(tester, find.text('1일 근무표대로 바꾸기'));
      expect(find.text('1일을 근무표대로 바꿨어요'), findsOneWidget);
      expect(space.duty.dutyOn('2026-12-10'), 'O');
      expect(space.duty.dutyOn('2026-12-12'), 'E');
      // The other one was looked at, and is still to be found.
      expect(find.text('근무표와 다른 날이 1일 있어요'), findsNothing);
      expect(find.text('내 달력과 다른 날 1일 보기'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(space.duty.dutyOn('2026-12-10'), 'D');
      await closeFriends(tester);
    });

    testWidgets('stay as they are when that is meant', (tester) async {
      final space = await open(tester);
      await _tap(tester, find.text('견줘 보기'));
      await _tap(tester, find.text('내 달력 그대로 두기'));
      expect(find.text('내 달력 그대로 둘게요'), findsOneWidget);
      expect(find.text('견줘 보기'), findsNothing);
      expect(space.duty.dutyOn('2026-12-10'), 'D');
      await _tap(tester, find.text('내 달력과 다른 날 2일 보기'));
      expect(find.text('데이 → 오프'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('says when the roster does not have me', (tester) async {
    final space = await WardSpace.open(
      isIn: false,
      before: (space) => space.wards.enter(space.ward, space.me, name: '김하란'),
    );
    await pumpWard(tester, space);
    expect(find.text('근무표에서 내 이름을 못 찾았어요'), findsOneWidget);
    expect(findTextContaining('‘김하란’으로 들어왔어요'), findsOneWidget);
    await _tap(tester, find.text('이름 고치기'));
    await tester.enterText(find.byType(TextField), '김하린');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('이 이름으로 찾기'));
    expect(find.text('‘김하린’의 근무로 달력을 채웠어요'), findsOneWidget);
    expect(find.text('근무표에서 내 이름을 못 찾았어요'), findsNothing);
    await closeFriends(tester);
  });

  group('somebody who would like to come in', () {
    Future<WardSpace> open(
      WidgetTester tester, {
      String name = '배나은',
      bool isInvited = true,
    }) async {
      final space = await WardSpace.open(
        isMine: true,
        before: (space) => space.wards.ask(
          space.ward,
          space.people[name]!,
          isInvited: isInvited,
        ),
      );
      await pumpWard(tester, space);
      return space;
    }

    testWidgets('comes in on my word', (tester) async {
      final space = await open(tester, isInvited: false);
      expect(findText('배나은님이 72병동에 들어오고 싶어 해요'), findsOneWidget);
      expect(findText('근무표에 있는 이름이에요'), findsOneWidget);
      expect(findText('초대 없이 병동 이름으로 찾아왔어요'), findsOneWidget);
      await _tap(tester, find.text('들어오게 하기'));
      expect(find.text('배나은님이 72병동에 들어왔어요'), findsOneWidget);
      expect(find.text('72병동 11'), findsOneWidget);
      expect(findText('1명은 아직이에요'), findsOneWidget);
      expect(space.ward.memberOf(space.people['배나은']!.id), isNotNull);
      expect(find.text('들어오게 하기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('is turned down without a word', (tester) async {
      final space = await open(tester);
      expect(findTextContaining('초대 없이'), findsNothing);
      await _tap(tester, find.text('거절'));
      expect(findText('거절했어요. 배나은님에게 알림은 가지 않아요'), findsOneWidget);
      expect(find.text('들어오게 하기'), findsNothing);
      expect(space.ward.requests.single.isDeclined, isTrue);
      await closeFriends(tester);
    });

    testWidgets('may have gone elsewhere meanwhile', (tester) async {
      final space = await open(tester);
      space.ward.requests.clear();
      await _tap(tester, find.text('들어오게 하기'));
      expect(find.text('배나은님이 72병동에 들어왔어요'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      await closeFriends(tester);
    });
  });

  group('the door', () {
    testWidgets('says what a ward is good for, and the ways in', (
      tester,
    ) async {
      final space = await WardSpace.open(isIn: false);
      await pumpWard(tester, space, opensWard: false);
      expect(find.byType(WardHead), findsNothing);
      expect(find.text('우리 병동을 만들어 볼까요?'), findsOneWidget);
      await _tap(tester, find.text('초대 코드 넣기'));
      expect(find.text('초대 코드로 들어가기'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('병동 만들기'));
      expect(find.text('어느 병동이에요?'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is found by the group button as well', (tester) async {
      final space = await WardSpace.open(isIn: false, friends: 2);
      await pumpWard(tester, space, opensWard: false);
      await _tap(tester, find.text('그룹'));
      expect(find.text('새 그룹'), findsOneWidget);
      await _tap(tester, find.text('초대 코드로 들어가기'));
      expect(find.text('병동에서 받은 여섯 글자를 넣어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says who is looking at my request', (tester) async {
      final space = await WardSpace.open(
        isIn: false,
        before: (space) => space.wards.ask(space.ward, space.me),
      );
      await pumpWard(tester, space, opensWard: false);
      expect(find.text('72병동에서 확인하고 있어요'), findsOneWidget);
      expect(findText('가나대학교병원 · 강예린님이 확인하면 알려드려요.'), findsOneWidget);
      await _tap(tester, find.text('요청 거두기'));
      expect(space.ward.requests, isEmpty);
      expect(find.text('우리 병동을 만들어 볼까요?'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says that it did not open, without blaming anybody', (
      tester,
    ) async {
      final space = await WardSpace.open(
        isIn: false,
        before: (space) =>
            space.wards.ask(space.ward, space.me, isInvited: false).isDeclined =
                true,
      );
      await pumpWard(tester, space, opensWard: false);
      expect(find.text('72병동에 들어가지 못했어요'), findsOneWidget);
      expect(findTextContaining('강예린'), findsNothing);
      await _tap(tester, find.text('다시 요청하기'));
      expect(find.widgetWithText(TextField, '가나대학교병원'), findsOneWidget);
      expect(find.widgetWithText(TextField, '72병동'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('지우기'));
      expect(find.text('우리 병동을 만들어 볼까요?'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  for (final (name, size, scale, isDark) in [
    ('a small phone', const Size(320, 2600), 1.0, false),
    ('large text', const Size(390, 4200), 2.0, false),
    (
      'large text on a small phone in the dark',
      const Size(320, 5200),
      2.0,
      true,
    ),
    ('a wide screen', const Size(1180, 1800), 1.0, false),
  ]) {
    testWidgets('fits $name', (tester) async {
      final space = await WardSpace.open(
        isMine: true,
        now: '2026-12-15 12:00',
        ids: 'D D E E O O N N O O D D O O E E O O',
        before: (space) {
          space.me.works('2026-12-01', 'D D E E O O N N O O D D O O E E O O');
          space.wards.ask(space.ward, space.people['배나은']!);
        },
      );
      await pumpWard(
        tester,
        space,
        size: size,
        textScale: scale,
        isDark: isDark,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(WardBoard), findsOneWidget);
      expect(find.byType(RosterTable), findsOneWidget);
      await closeFriends(tester);
    });
  }
}
