import 'dart:async';

import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_create_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_invite_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_join_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_leave_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_member_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_page.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_roster_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_settings_sheet.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_ward_server.dart';
import '../../../helpers/friend_space.dart' show closeFriends;
import '../../../helpers/sharing_phone.dart';
import '../../../helpers/shown_text.dart';
import '../../../helpers/ward_space.dart';

/// Opens a sheet over the tab about the ward.
Future<void> _open(
  WidgetTester tester,
  WardSpace space,
  Future<Object?> Function(BuildContext context) show, {
  Size size = const Size(390, 1600),
  double textScale = 1,
  bool isDark = false,
}) async {
  await pumpWard(
    tester,
    space,
    size: size,
    textScale: textScale,
    isDark: isDark,
  );
  unawaited(show(tester.element(find.byType(DutyFriendsView))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Leaves the login page after signing in, and lets the page notice.
Future<void> _signIn(WidgetTester tester, WardSpace space) async {
  space.signIn();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Waits until nothing lies over the foot of a sheet any more.
Future<void> _letSnackBarsGo(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

/// In the sheet that is in front.
Finder _inSheet(Finder what) =>
    find.descendant(of: find.byType(ConditionSheet).last, matching: what);

bool _canApply(WidgetTester tester, String label) => tester
    .widget<AppNormalButton>(find.widgetWithText(AppNormalButton, label))
    .enabled;

void main() {
  group('somebody of the ward', () {
    Future<WardSpace> open(
      WidgetTester tester,
      String name, {
      bool isMine = false,
      int friends = 0,
      void Function(WardSpace space)? before,
    }) async {
      final space = await WardSpace.open(
        isMine: isMine,
        friends: friends,
        before: before,
      );
      await _open(
        tester,
        space,
        (context) => WardMemberSheet.show(context, space.numberOf(name)),
      );
      space.takeTold();
      return space;
    }

    testWidgets('has their month beside mine', (tester) async {
      await open(tester, '강예린');
      expect(_inSheet(find.text('강예린')), findsWidgets);
      expect(findText('병동 담당'), findsOneWidget);
      // The 11th of December, and the 25th.
      expect(findTextContaining('같이 쉬'), findsWidgets);
      expect(find.text('병동에서 내보내기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('is asked to be friends by the name they know', (tester) async {
      final space = await open(
        tester,
        '윤채원',
        before: (space) => space.me.hasChosen = false,
      );
      expect(find.text('친구 되기'), findsOneWidget);
      expect(findText('‘김하린’ 이름으로 요청'), findsOneWidget);
      await _tap(tester, find.text('친구 되기'));
      expect(space.takeTold(), [
        allOf(startsWith('PUT'), contains('김하린')),
        startsWith('POST /v1/ward/members/${space.numberOf('윤채원')}'),
      ]);
      await _tap(tester, find.text('친구 요청을 보냈어요'));
      expect(find.text('친구 되기'), findsOneWidget);
      expect(
        space.server.requestIdOf(space.me.id, space.people['윤채원']!.id),
        isNull,
      );
      await closeFriends(tester);
    });

    testWidgets('who is a friend already leads to them', (tester) async {
      await open(tester, '강예린', friends: 1);
      expect(find.text('친구 되기'), findsNothing);
      await _tap(tester, find.text('내 친구'));
      expect(find.byType(FriendSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('can be put out, and taken in again at once', (tester) async {
      final space = await open(tester, '윤채원', isMine: true);
      await _tap(tester, find.text('병동에서 내보내기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(findText('윤채원님을 내보냈어요'), findsOneWidget);
      expect(find.text('72병동 9'), findsOneWidget);
      expect(space.takeTold(), isEmpty);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(find.text('72병동 10'), findsOneWidget);
      await closeFriends(tester);
      expect(space.takeTold(), isEmpty);
      expect(space.ward.memberOf(space.people['윤채원']!.id), isNotNull);
    });

    testWidgets('is put out for good after a while', (tester) async {
      final space = await open(tester, '윤채원', isMine: true);
      final id = space.numberOf('윤채원');
      await _tap(tester, find.text('병동에서 내보내기'));
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      final me = space.numberOf(WardSpace.myName);
      expect(space.takeTold(), ['DELETE /v1/ward/members/$id?me=$me']);
      expect(space.ward.memberOf(space.people['윤채원']!.id), isNull);
      await closeFriends(tester);
    });

    testWidgets('may be let put rosters in', (tester) async {
      final space = await open(
        tester,
        '박지수',
        isMine: true,
        before: (space) => space.ward.isOpenToUploads = false,
      );
      await _tap(tester, find.text('근무표 올리기 맡기기'));
      expect(space.ward.memberOf(space.people['박지수']!.id)!.isUploader, isTrue);
      expect(findText('근무표 담당'), findsOneWidget);
      space.line.trouble = 500;
      await _tap(tester, find.text('근무표 올리기 맡기기'));
      expect(findText('바꾸지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(findText('근무표 담당'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('may be gone meanwhile', (tester) async {
      final space = await open(tester, '윤채원');
      space.ward.members.removeWhere((it) => it.name == '윤채원');
      await space.service.wards.refresh();
      await tester.pumpAndSettle();
      expect(find.text('지금은 볼 수 없는 사람이에요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('settings', () {
    testWidgets('say what the ward sees of me', (tester) async {
      final space = await WardSpace.open();
      await _open(tester, space, WardSettingsSheet.show);
      expect(find.text('72병동 설정'), findsOneWidget);
      expect(findText('가나대학교병원 · 담당 강예린님'), findsOneWidget);
      // What holds for everybody is not mine to change.
      expect(find.text('들어올 때 내가 확인하기'), findsNothing);
      expect(findTextContaining('퇴사하거나'), findsNothing);
      space.takeTold();
      await _tap(tester, find.text('오늘부터'));
      expect(findText('지난 근무는 비공개'), findsOneWidget);
      await _tap(tester, find.text('새 근무표 알림'));
      expect(space.takeTold(), hasLength(2));
      final mine = space.ward.memberOf(space.me.id)!;
      expect((mine.visibility, mine.hearsOfRosters), ('TODAY', false));
      await closeFriends(tester);
    });

    testWidgets('hold for everybody where the ward is mine', (tester) async {
      final space = await WardSpace.open(isMine: true);
      await _open(tester, space, WardSettingsSheet.show);
      expect(find.text('가나대학교병원 · 내가 담당'), findsOneWidget);
      await _tap(tester, find.text('들어올 때 내가 확인하기'));
      await _tap(tester, find.text('누구나 근무표 올리기'));
      expect(space.ward.asksFirst, isFalse);
      expect(space.ward.isOpenToUploads, isFalse);
      expect(findText('나와 맡긴 사람만'), findsOneWidget);
      await _tap(tester, _inSheet(find.text('윤채원')));
      expect(find.byType(WardMemberSheet), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('go back when they could not be saved', (tester) async {
      final space = await WardSpace.open();
      await _open(tester, space, WardSettingsSheet.show);
      space.line.trouble = 0;
      await _tap(tester, find.text('오늘부터'));
      expect(findText('바꾸지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(findText('그보다 앞선 달은 비공개'), findsOneWidget);
      await closeFriends(tester);
    });

    for (final hasRoster in [true, false]) {
      testWidgets(
        'lead to my name ${hasRoster ? 'in the roster' : 'before a roster'}',
        (tester) async {
          final space = await WardSpace.open(hasRoster: hasRoster);
          await _open(tester, space, WardSettingsSheet.show);
          await _tap(tester, find.text('내 이름'));
          expect(find.byType(WardNameSheet), findsOneWidget);
          await closeFriends(tester);
        },
      );
    }
  });

  group('my name in the ward', () {
    Future<WardSpace> open(WidgetTester tester, {bool hasRoster = true}) async {
      final space = await WardSpace.open(hasRoster: hasRoster);
      await _open(tester, space, WardNameSheet.show);
      return space;
    }

    testWidgets('has to be one nobody has', (tester) async {
      await open(tester);
      expect(_canApply(tester, '저장'), isFalse);
      await tester.enterText(find.byType(TextField), '강예린');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('저장'));
      expect(findText('‘강예린’으로 이미 들어온 사람이 있어요'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '김하림');
      await tester.pumpAndSettle();
      expect(findTextContaining('이미 들어온'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('may be one the rosters do not have, once that is said', (
      tester,
    ) async {
      final space = await open(tester);
      await tester.enterText(find.byType(TextField), '김하림');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('저장'));
      expect(findText('근무표에 ‘김하림’ 이름이 없어요'), findsOneWidget);
      expect(space.ward.memberOf(space.me.id)!.name, '김하린');

      // Another one is looked up first again.
      await tester.enterText(find.byType(TextField), '김하립');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('저장'));
      await _tap(tester, find.text('그래도 바꾸기'));
      expect(findText('이름을 바꿨어요'), findsOneWidget);
      expect(space.ward.memberOf(space.me.id)!.name, '김하립');
      await closeFriends(tester);
    });

    testWidgets('is put right at once before a roster', (tester) async {
      final space = await open(tester, hasRoster: false);
      await tester.enterText(find.byType(TextField), '김하림');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('저장'));
      expect(findText('이름을 바꿨어요'), findsOneWidget);
      expect(space.ward.memberOf(space.me.id)!.name, '김하림');
      await closeFriends(tester);
    });

    testWidgets('is not guessed at for ever', (tester) async {
      await open(tester);
      for (var i = 0; i < 6; i++) {
        await tester.enterText(find.byType(TextField), '아무개$i');
        await tester.pumpAndSettle();
        await _tap(tester, find.text('저장'));
      }
      expect(findText('여러 번 틀렸어요. 10분 뒤에 다시 해 주세요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('leaving', () {
    testWidgets('keeps my calendar', (tester) async {
      final space = await WardSpace.open();
      await _open(tester, space, WardSettingsSheet.show);
      await _tap(tester, find.text('병동 나가기'));
      expect(find.text('72병동에서 나갈까요?'), findsOneWidget);
      expect(findText('내 달력의 근무는 그대로'), findsOneWidget);
      expect(findText('병동에서는 내 근무 삭제'), findsOneWidget);
      await _tap(tester, find.text('나가기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(findText('72병동에서 나왔어요'), findsOneWidget);
      expect(find.byType(WardPage), findsNothing);
      expect(space.ward.memberOf(space.me.id), isNull);
      expect(space.duty.dutyOn('2026-12-08'), 'N');
      await closeFriends(tester);
    });

    testWidgets('hands the ward on first', (tester) async {
      final space = await WardSpace.open(isMine: true);
      await _open(tester, space, WardLeaveSheet.show);
      expect(_canApply(tester, '맡을 사람을 골라 주세요'), isFalse);
      await _tap(tester, _inSheet(find.widgetWithText(FriendRow, '강예린')));
      await _tap(tester, find.text('강예린님에게 맡기고 나가기'));
      expect(space.ward.owner.name, '강예린');
      expect(space.ward.memberOf(space.me.id), isNull);
      await closeFriends(tester);
    });

    testWidgets('of the last one ends it', (tester) async {
      final space = await WardSpace.open(isMine: true, inside: 1);
      await _open(tester, space, WardLeaveSheet.show);
      expect(find.text('마지막 사람이 나가면 병동이 없어져요'), findsOneWidget);
      expect(findText('올린 근무표도 함께 삭제'), findsOneWidget);
      await _tap(tester, find.text('나가기'));
      expect(space.wards.all, isEmpty);
      await closeFriends(tester);
    });

    testWidgets('stays put when it does not work', (tester) async {
      final space = await WardSpace.open();
      await _open(tester, space, WardLeaveSheet.show);
      space.line.trouble = 0;
      await _tap(tester, find.text('나가기'));
      expect(findText('나가지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(find.byType(WardLeaveSheet), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('handing it over', () {
    testWidgets('leaves me in the ward', (tester) async {
      final space = await WardSpace.open(isMine: true);
      await _open(tester, space, WardSettingsSheet.show);
      await _tap(tester, find.text('병동 담당 넘기기'));
      expect(find.text('72병동 담당을 넘길까요?'), findsOneWidget);
      expect(findText('나는 병동에 그대로'), findsOneWidget);
      expect(_canApply(tester, '맡을 사람을 골라 주세요'), isFalse);
      await _tap(tester, _inSheet(find.widgetWithText(FriendRow, '강예린')));
      await _tap(tester, find.text('강예린님에게 넘기기'));
      expect(findText('강예린님이 72병동 담당이 됐어요'), findsOneWidget);
      expect(space.ward.owner.name, '강예린');
      expect(space.ward.memberOf(space.me.id), isNotNull);
      // What only whoever looks after it may do is gone from the settings.
      expect(findText('가나대학교병원 · 담당 강예린님'), findsOneWidget);
      expect(find.text('들어올 때 내가 확인하기'), findsNothing);
      expect(find.text('병동 담당 넘기기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('starts from somebody as well', (tester) async {
      final space = await WardSpace.open(isMine: true);
      await _open(
        tester,
        space,
        (context) => WardMemberSheet.show(context, space.numberOf('윤채원')),
      );
      await _tap(tester, find.text('병동 담당 넘기기'));
      await _tap(tester, find.text('윤채원님에게 넘기기'));
      expect(space.ward.owner.name, '윤채원');
      expect(find.text('병동 담당'), findsOneWidget);
      expect(find.text('병동에서 내보내기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('waits for somebody to be there', (tester) async {
      final space = await WardSpace.open(isMine: true, inside: 1);
      await _open(tester, space, WardSettingsSheet.show);
      expect(findText('함께 보는 사람이 생긴 뒤에'), findsOneWidget);
      await tester.tap(find.text('병동 담당 넘기기'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(WardLeaveSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('stays as it was when it does not work', (tester) async {
      final space = await WardSpace.open(isMine: true);
      await _open(
        tester,
        space,
        (context) =>
            WardLeaveSheet.handOver(context, to: space.numberOf('강예린')),
      );
      space.line.trouble = 0;
      await _tap(tester, find.text('강예린님에게 넘기기'));
      expect(findText('넘기지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
      expect(space.keeper.ward!.me.isOwner, isTrue);
      await closeFriends(tester);
    });

    testWidgets('finds somebody among many', (tester) async {
      final space = await WardSpace.open(
        isMine: true,
        before: (space) {
          for (var i = 0; i < 40; i++) {
            space.wards.enter(space.ward, space.server.add('간호사$i'));
          }
        },
      );
      await _open(tester, space, WardLeaveSheet.handOver);
      await tester.enterText(find.byType(TextField), 'ㅎㅅㅎ');
      await tester.pumpAndSettle();
      expect(_inSheet(find.byType(FriendRow)), findsOneWidget);
      await _tap(tester, _inSheet(find.widgetWithText(FriendRow, '한소희')));
      await _tap(tester, find.text('한소희님에게 넘기기'));
      expect(space.ward.owner.name, '한소희');
      await closeFriends(tester);
    });
  });

  group('inviting', () {
    testWidgets('goes by the code while the website has no page', (
      tester,
    ) async {
      final space = await WardSpace.open(isMine: true);
      final phone = SharingPhone(tester);
      await _open(tester, space, WardInviteSheet.show);
      final code = space.ward.code;
      final shown = '${code.substring(0, 3)} ${code.substring(3)}';
      expect(find.text('72병동에 초대하기'), findsOneWidget);
      expect(find.text(shown), findsOneWidget);
      expect(find.byType(QrView), findsNothing);
      expect(findText('12월 15일까지 유효'), findsOneWidget);
      expect(_inSheet(findTextContaining('아직 안 들어온 사람')), findsOneWidget);
      expect(_inSheet(find.text('배○은')), findsOneWidget);
      await _tap(tester, find.text('코드 복사'));
      expect(phone.copied, [shown]);
      await _letSnackBarsGo(tester);
      await _tap(tester, find.text('초대 보내기'));
      expect(phone.shared.single, contains('가나대학교병원 72병동'));
      expect(phone.shared.single, contains(shown));
      expect(phone.shared.single, isNot(contains('http')));
      await closeFriends(tester);
    });

    testWidgets('goes by a link as soon as it leads somewhere', (tester) async {
      final space = await WardSpace.open(pages: {'w'});
      final phone = SharingPhone(tester);
      await _open(tester, space, WardInviteSheet.show);
      final url = 'https://www.dutyit.net/w/${space.ward.token}';
      await _tap(tester, find.text('QR로 보기'));
      expect(tester.widget<QrView>(find.byType(QrView)).text, url);
      expect(findTextContaining('강예린님 확인 후 참여'), findsOneWidget);
      await _tap(tester, find.text('링크 복사'));
      expect(phone.copied, [url]);
      await _letSnackBarsGo(tester);
      await _tap(tester, find.text('초대 보내기'));
      expect(phone.shared.single, contains(url));
      await closeFriends(tester);
    });

    testWidgets('closes the ways in that were handed out', (tester) async {
      final space = await WardSpace.open();
      await _open(tester, space, WardInviteSheet.show);
      final before = space.ward.code;
      await _tap(tester, find.text('새 코드로 바꾸기'));
      expect(findText('새 코드로 바꿀까요?'), findsOneWidget);
      await tester.tap(find.text('바꾸기'));
      await tester.pumpAndSettle();
      expect(space.ward.code, isNot(before));
      final code = space.ward.code;
      expect(
        find.text('${code.substring(0, 3)} ${code.substring(3)}'),
        findsOneWidget,
      );
      await closeFriends(tester);
    });

    testWidgets('says so where there is no code to be had', (tester) async {
      final space = await WardSpace.open();
      space.line
        ..trouble = 0
        ..troubledAt = 'GET /v1/ward/invite';
      await _open(tester, space, WardInviteSheet.show);
      expect(findText('초대 코드를 받지 못했어요. 연결을 확인해 주세요.'), findsOneWidget);
      expect(find.text('초대 보내기'), findsNothing);
      space.line.trouble = null;
      await _tap(tester, _inSheet(find.text('다시 시도')));
      expect(find.text('초대 보내기'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('coming in', () {
    Future<void> enterCode(WidgetTester tester, String code) async {
      await tester.enterText(find.byType(TextField), code);
      await tester.pumpAndSettle();
    }

    testWidgets('by a code, under my name in the roster', (tester) async {
      final space = await WardSpace.open(
        isIn: false,
        ids: '',
        before: (space) {
          space.ward.asksFirst = false;
          space.me.hasChosen = false;
        },
      );
      await _open(tester, space, WardJoinSheet.show);
      expect(_canApply(tester, '병동 찾기'), isFalse);
      final code = space.ward.code.toLowerCase();
      await enterCode(tester, '${code.substring(0, 3)}-${code.substring(3)}');
      expect(find.text('72병동에 초대받았어요'), findsOneWidget);
      expect(find.text('가나대학교병원 · 9명'), findsOneWidget);

      expect(_canApply(tester, '근무표에서 내 이름 찾기'), isFalse);
      await tester.enterText(find.byType(TextField), '김하린');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('근무표에서 내 이름 찾기'));
      expect(findText('근무표에서 김하린님을 찾았어요'), findsOneWidget);
      expect(findText('12월 근무 31칸을 내 달력의 빈 날에 채우기'), findsOneWidget);
      await _tap(tester, find.text('예전 것도'));
      await _tap(tester, find.text('들어가기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(findText('72병동에 들어왔어요'), findsOneWidget);
      expect(space.duty.space.friends.scope.value, FriendScope.ward);
      expect(space.ward.memberOf(space.me.id)!.visibility, 'ALL');
      expect(space.me.duties['2026-12-08'], 'N');
      await closeFriends(tester);
    });

    testWidgets('may have to wait for a word', (tester) async {
      final space = await WardSpace.open(isIn: false);
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: space.ward.token),
      );
      // Friends know me by it already.
      expect(find.widgetWithText(TextField, '김하린'), findsOneWidget);
      await _tap(tester, find.text('근무표에서 내 이름 찾기'));
      await _tap(tester, find.text('들어가기'));
      expect(find.text('강예린님 확인 대기 중'), findsOneWidget);
      await _tap(tester, find.text('확인'));
      expect(find.text('72병동에서 확인 중'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('works with a name the roster does not have yet', (
      tester,
    ) async {
      final space = await WardSpace.open(
        isIn: false,
        before: (space) => space.ward.asksFirst = false,
      );
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: space.ward.token),
      );
      await tester.enterText(find.byType(TextField), '김새봄');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('근무표에서 내 이름 찾기'));
      expect(findText('근무표에 아직 ‘김새봄’ 이름이 없어요'), findsOneWidget);
      // Another name has to be looked for again.
      await tester.enterText(find.byType(TextField), '강예린');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('근무표에서 내 이름 찾기'));
      expect(findTextContaining('이미 ‘강예린’ 이름으로 들어온'), findsOneWidget);
      expect(_canApply(tester, '들어가기'), isFalse);
      await tester.enterText(find.byType(TextField), '김새봄');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('들어가기'));
      expect(space.ward.memberOf(space.me.id)!.name, '김새봄');
      expect(find.text('근무표에서 내 이름을 못 찾았어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says why a code leads nowhere', (tester) async {
      final space = await WardSpace.open(isIn: false);
      await _open(tester, space, WardJoinSheet.show);
      await enterCode(tester, 'AAAAAA');
      expect(findText('이 코드로 열린 병동이 없어요. 한 번 더 확인해 주세요'), findsOneWidget);
      for (var i = 2; i < 8; i++) {
        await enterCode(tester, 'AAAAA');
        await enterCode(tester, 'AAAAA$i');
      }
      expect(findText('코드를 여러 번 틀렸어요. 10분 뒤에 다시 넣어 주세요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('asks for the login once it is clear what for', (tester) async {
      final space = await WardSpace.open(isIn: false, isSignedIn: false);
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: space.ward.token),
      );
      expect(find.text('72병동에 초대받았어요'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await _tap(tester, find.text('로그인하고 들어가기'));
      expect(find.text('로그인 화면'), findsOneWidget);
      await _signIn(tester, space);
      expect(find.text('72병동에 초대받았어요'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('notices that the ward is mine', (tester) async {
      final space = await WardSpace.open();
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: space.ward.token),
      );
      expect(find.text('이미 들어와 있는 병동'), findsOneWidget);
      await _tap(tester, find.text('보러 가기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(find.byType(WardPage), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('leaves me in the ward I am in', (tester) async {
      late FakeWard other;
      final space = await WardSpace.open(
        before: (space) => other = space.wards.open(
          space.server.add('수간호사'),
          name: '중환자실',
          asksFirst: false,
        ),
      );
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: other.token),
      );
      await tester.enterText(find.byType(TextField), '김하린');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('근무표에서 내 이름 찾기'));
      await _tap(tester, find.text('들어가기'));
      expect(findText('중환자실에 들어왔어요'), findsOneWidget);
      expect(space.wards.wardsOf(space.me.id), [space.ward, other]);
      // It is the one to look at, and the other stands beside it.
      expect(space.keeper.ward!.name, '중환자실');
      expect(find.text('72병동 10'), findsOneWidget);
      expect(find.text('중환자실 2'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('has an end at five', (tester) async {
      late FakeWard other;
      final space = await WardSpace.open(
        before: (space) {
          final head = space.server.add('수간호사');
          for (final name in ['응급실', '분만실', '수술실']) {
            space.wards.enter(space.wards.open(head, name: name), space.me);
          }
          // One that I wait for counts as well.
          space.wards.ask(space.wards.open(head, name: '신생아실'), space.me);
          other = space.wards.open(head, name: '중환자실');
        },
      );
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: other.token),
      );
      expect(find.text('중환자실에 초대받았어요'), findsOneWidget);
      expect(findTextContaining('병동은 5곳까지 들어갈 수 있어요'), findsOneWidget);
      expect(find.text('근무표에서 내 이름 찾기'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('by a link that is over says so', (tester) async {
      final space = await WardSpace.open(isIn: false);
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: 'long-gone-token'),
      );
      expect(find.text('닫혔거나 없는 초대예요'), findsOneWidget);
      await _tap(tester, find.text('확인'));
      expect(find.byType(ConditionSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('by a link can be tried again without a connection', (
      tester,
    ) async {
      final space = await WardSpace.open(isIn: false);
      space.line
        ..trouble = 0
        ..troubledAt = 'GET /v1/wards/open/';
      await _open(
        tester,
        space,
        (context) => WardJoinSheet.show(context, token: space.ward.token),
      );
      expect(find.text('초대를 열지 못했어요'), findsOneWidget);
      space.line.trouble = null;
      await _tap(tester, find.text('다시 열기'));
      expect(find.text('72병동에 초대받았어요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('opening a ward', () {
    Finder field(int index) => find.byType(TextField).at(index);

    Future<WardSpace> open(WidgetTester tester) async {
      final space = await WardSpace.open(
        isIn: false,
        before: (space) => space.me.hasChosen = false,
      );
      space.line.hospitals.addAll({'다라의료원': '서울 어느 구', '다라요양병원': ''});
      await _open(tester, space, WardCreateSheet.show);
      return space;
    }

    testWidgets('asks which one, then what holds in it', (tester) async {
      final space = await open(tester);
      expect(_canApply(tester, '병원과 병동을 적어 주세요'), isFalse);
      await tester.enterText(field(0), '다라');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('다라요양병원'), findsOneWidget);
      await _tap(tester, find.text('다라의료원'));
      expect(find.widgetWithText(TextField, '다라의료원'), findsOneWidget);
      expect(find.text('다라요양병원'), findsNothing);

      await tester.enterText(field(1), '중환자실');
      await tester.pumpAndSettle();
      expect(_canApply(tester, '내 이름을 적어 주세요'), isFalse);
      await tester.enterText(field(2), '김하린');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('다음'));

      expect(find.text('병동에 보이는 모습'), findsOneWidget);
      await _tap(tester, find.text('들어올 때 내가 확인하기'));
      await _tap(tester, find.text('중환자실 만들기'));
      expect(findText('중환자실 병동이 열렸어요'), findsOneWidget);
      final ward = space.wards.wardOf(space.me.id)!;
      expect((ward.hospital, ward.name), ('다라의료원', '중환자실'));
      expect((ward.asksFirst, ward.isOpenToUploads), (false, true));
      expect(ward.owner.name, '김하린');
      expect(find.byType(WardPage), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('does not tell whether others have one by that name', (
      tester,
    ) async {
      final space = await open(tester);
      await tester.enterText(field(0), space.ward.hospital);
      await tester.enterText(field(1), space.ward.name);
      await tester.enterText(field(2), '김하린');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(findTextContaining('이미 있는'), findsNothing);
      expect(findTextContaining('명이'), findsNothing);
      await _tap(tester, find.text('다음'));
      await _tap(tester, find.text('72병동 만들기'));
      expect(findText('72병동이 열렸어요'), findsOneWidget);
      final mine = space.wards.wardOf(space.me.id)!;
      expect(mine, isNot(space.ward));
      expect(mine.members, hasLength(1));
      await closeFriends(tester);
    });

    testWidgets('leads those with a code to where they put it in', (
      tester,
    ) async {
      await open(tester);
      await _tap(tester, find.text('초대 코드 넣기').last);
      expect(find.byType(WardCreateSheet), findsNothing);
      expect(find.text('초대 코드로 들어가기'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('a roster that is there', () {
    testWidgets('can be taken away from everybody', (tester) async {
      final space = await WardSpace.open(isMine: true);
      await pumpWard(tester, space);
      expect(space.me.duties['2026-12-08'], 'N');
      await _tap(tester, find.byTooltip('12월 근무표 바꾸기'));
      expect(find.byType(WardRosterSheet), findsOneWidget);
      await _tap(tester, find.text('지우기'));
      expect(findText('12월 근무표를 지울까요?'), findsOneWidget);
      await tester.tap(find.text('지우기').last);
      await tester.pumpAndSettle();
      expect(findText('12월 근무표를 지웠어요'), findsOneWidget);
      expect(find.byType(WardRosterSheet), findsNothing);
      expect(space.ward.rosters, isEmpty);
      expect(space.me.duties, isEmpty);
      await closeFriends(tester);
    });

    testWidgets('is only for whoever put it in to take away', (tester) async {
      final space = await WardSpace.open();
      await pumpWard(tester, space);
      await _tap(tester, find.byTooltip('12월 근무표 바꾸기'));
      expect(find.text('다시 올리기'), findsOneWidget);
      expect(find.text('지우기'), findsNothing);
      await closeFriends(tester);
    });
  });

  for (final (name, size, scale, isDark) in [
    ('a small phone', const Size(320, 568), 1.0, false),
    (
      'large text on a small phone in the dark',
      const Size(320, 640),
      2.0,
      true,
    ),
    ('a wide screen', const Size(1180, 820), 1.0, false),
  ]) {
    testWidgets('all of them fit $name', (tester) async {
      final space = await WardSpace.open(isMine: true, pages: {'w'});
      late FakeWard other;
      final sheets = <Future<Object?> Function(BuildContext)>[
        WardSettingsSheet.show,
        WardInviteSheet.show,
        WardNameSheet.show,
        WardLeaveSheet.show,
        WardLeaveSheet.handOver,
        WardCreateSheet.show,
        WardJoinSheet.show,
        (context) => WardMemberSheet.show(context, space.numberOf('윤채원')),
        (context) => WardJoinSheet.show(context, token: space.ward.token),
        (context) => WardJoinSheet.show(context, token: other.token),
        (context) => WardRosterSheet.show(
          context,
          DateTime.utc(2026, 12),
          canUpload: true,
          canDelete: true,
        ),
      ];
      other = space.wards.open(space.server.add('수간호사'), name: '중환자실');
      await pumpWard(
        tester,
        space,
        size: size,
        textScale: scale,
        isDark: isDark,
      );
      final context = tester.element(find.byType(DutyFriendsView));
      for (final show in sheets) {
        unawaited(show(context));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ConditionSheet), findsOneWidget);
        Navigator.of(context).pop();
        await tester.pumpAndSettle();
      }
      expect(WardVisibility.values, hasLength(3));
      await closeFriends(tester);
    });
  }
}
