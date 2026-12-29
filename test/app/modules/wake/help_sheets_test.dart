import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_helper_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_mission_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_request_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_requests_sheet.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_url_launcher.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/fake_wake_server.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

const _contacts = MethodChannel('com.dutyit.app/contacts');
const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

/// The evening before a day duty, with friends who may be asked.
Future<FriendSpace> _open(
  WidgetTester tester,
  Future<void> Function(BuildContext context) show, {
  List<String> names = const ['김서연', '박지우', '최유나'],
  String now = '2026-12-08 21:30',
  bool isSignedIn = true,
  bool letsAlarmsIn = true,
  void Function(FriendSpace space, FakeWakeServer waking)? before,
}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_permissions, (
    call,
  ) async {
    final answer = letsAlarmsIn ? 1 : 0;
    return call.method == 'requestPermissions'
        ? {for (final it in call.arguments as List) it: answer}
        : answer;
  });
  final space = await FriendSpace.open(
    names: names,
    now: now,
    ids: 'E D D E E O O',
    isSignedIn: isSignedIn,
    wake: FakeWakePhone(),
    before: (space) => before?.call(space, space.server.wake!),
  );
  space.duty.store.saveTiming(
    commuteMinutes: 40,
    prepareMinutes: 60,
    earlyMinutes: 0,
  );
  await pumpFriends(tester);
  unawaited(show(tester.element(find.byType(DutyFriendsView))));
  await tester.pumpAndSettle();
  return space;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The person picks [answer] from the contacts, or leaves without.
void _pickFrom(WidgetTester tester, Map<String, String>? answer) => tester
    .binding
    .defaultBinaryMessenger
    .setMockMethodCallHandler(_contacts, (call) async => answer);

FakePerson _person(FriendSpace space, String name) => space.people[name]!;

/// 김서연 did not answer to an alarm of 05:20 on the 9th.
void _isSilent(FriendSpace space, FakeWakeServer waking) {
  waking.ask(_person(space, '김서연'), space.me, isAccepted: true);
  final alarm = waking.rings(
    _person(space, '김서연'),
    '2026-12-09',
    '2026-12-09 05:20',
  );
  alarm.alertedAt = FakeWakeServer.instantOf('2026-12-09 05:30');
}

void main() {
  group('who is to call', () {
    // The page behind has rows of its own.
    final rows = find.descendant(
      of: find.byType(WakeHelperSheet),
      matching: find.byType(FriendRow),
    );
    Finder row(String name) => find.descendant(
      of: find.byType(WakeHelperSheet),
      matching: find.widgetWithText(FriendRow, name),
    );
    bool isChosen(WidgetTester tester, String name) =>
        tester.widget<FriendRow>(row(name)).isChecked!;
    AppNormalButton button(WidgetTester tester) => tester.widget(
      find.descendant(
        of: find.byType(WakeHelperSheet),
        matching: find.byType(AppNormalButton),
      ),
    );

    void rosters(FriendSpace space, FakeWakeServer waking) {
      _person(space, '김서연').works('2026-12-08', 'E O D');
      _person(space, '박지우').works('2026-12-08', 'N N O');
      _person(space, '최유나').works('2026-12-08', 'O D E');
    }

    testWidgets('is asked by a button, not by a tap in the list', (
      tester,
    ) async {
      final space = await _open(tester, WakeHelperSheet.show, before: rosters);
      // Whoever gets up at the same time first, then who is up anyway.
      expect(
        tester.widgetList<FriendRow>(rows).map((it) => it.name),
        containsAllInOrder(['최유나', '박지우', '김서연', '정하지 않기']),
      );
      expect(findText('9일 같은 데이라 비슷한 시간에 일어나요'), findsOneWidget);
      expect(findText('9일 07:00까지 나이트라 깨 있어요'), findsOneWidget);
      expect(isChosen(tester, '정하지 않기'), isTrue);
      expect(button(tester).enabled, isFalse);

      space.takeTold();
      await _tap(tester, row('박지우'));
      expect(space.takeTold(), isEmpty);
      expect(isChosen(tester, '박지우'), isTrue);
      expect(isChosen(tester, '정하지 않기'), isFalse);
      await _tap(tester, find.text('부탁 보내기'));
      expect(space.takeTold(), [
        'PUT /v1/wake/helper {"friendId":${space.numbers['박지우']}}',
      ]);
      expect(find.byType(WakeHelperSheet), findsNothing);
      expect(space.duty.help.helper.value?.name, '박지우');
      await closeFriends(tester);
    });

    testWidgets('can be nobody again', (tester) async {
      final space = await _open(
        tester,
        WakeHelperSheet.show,
        before: (space, waking) {
          rosters(space, waking);
          waking.ask(space.me, _person(space, '박지우'), isAccepted: true);
        },
      );
      expect(tester.widgetList<FriendRow>(rows).first.name, '박지우');
      expect(findText('깨워 주기로 했어요'), findsOneWidget);
      // What holds is not asked for once more.
      expect(button(tester).enabled, isFalse);
      await _tap(tester, row('정하지 않기'));
      await _tap(tester, find.text('그만 부탁하기'));
      expect(space.duty.help.helper.value, isNull);
      expect(find.byType(WakeHelperSheet), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('stays as it was when it does not get through', (tester) async {
      final space = await _open(tester, WakeHelperSheet.show, before: rosters);
      space.line.trouble = 409;
      await _tap(tester, row('김서연'));
      await _tap(tester, find.text('부탁 보내기'));
      expect(findText('차단한 사람이에요. 차단을 풀면 부탁할 수 있어요'), findsOneWidget);
      expect(find.byType(WakeHelperSheet), findsOneWidget);
      expect(isChosen(tester, '김서연'), isTrue);
      space.line.trouble = null;
      await closeFriends(tester);
    });

    testWidgets('is looked for among many', (tester) async {
      await _open(
        tester,
        WakeHelperSheet.show,
        names: [
          for (var i = 1; i <= 14; i++)
            '이름${String.fromCharCode(0xAC00 + i * 588)}',
        ],
      );
      expect(rows, findsNWidgets(7));
      expect(find.byType(TextField), findsNothing);
      await _tap(tester, find.text('14명 모두 보기'));
      expect(rows, findsNWidgets(15));
      await tester.enterText(find.byType(TextField), '없는사람');
      await tester.pumpAndSettle();
      expect(findText('‘없는사람’님을 못 찾았어요'), findsOneWidget);
      // Nobody at all can be picked in any case.
      expect(rows, findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('takes an account, which it says first', (tester) async {
      await _open(tester, WakeHelperSheet.show, isSignedIn: false);
      expect(findText('폰이 꺼져 있어도 전화로 깨워 줘요'), findsOneWidget);
      await _tap(tester, find.text('로그인하고 고르기'));
      expect(find.text('로그인 화면'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('has to be a friend or of the ward', (tester) async {
      await _open(tester, WakeHelperSheet.show, names: const []);
      expect(findText('부탁할 사람이 아직 없어요'), findsOneWidget);
      expect(find.text('친구 추가하기'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('getting up with others', () {
    void sameDuties(FriendSpace space, FakeWakeServer waking) {
      _person(space, '김서연').works('2026-12-08', 'E D D');
      _person(space, '최유나').works('2026-12-08', 'O D E');
    }

    Finder row(String title) => find.widgetWithText(SettingsTile, title);

    testWidgets('says with whom, and who is to call', (tester) async {
      final space = await _open(
        tester,
        WakeMissionSheet.show,
        before: sameDuties,
      );
      expect(
        findText('9일 데이는 김서연 · 최유나님과 같아요.\n일어났는지만 서로 보여요'),
        findsOneWidget,
      );
      expect(findText('10분 동안 답이 없으면 전화를 부탁해요'), findsOneWidget);
      await _tap(tester, row('깨워 줄 사람'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(WakeHelperSheet),
          matching: find.widgetWithText(FriendRow, '박지우'),
        ),
      );
      await _tap(tester, find.text('부탁 보내기'));
      expect(findText('박지우님이 부탁을 받으면 켜져요'), findsOneWidget);
      space.server.wake!.ask(space.me, _person(space, '박지우'), isAccepted: true);
      await space.duty.help.refresh();
      await tester.pumpAndSettle();
      expect(findText('박지우님이 깨워 주기로 했어요'), findsOneWidget);

      await _tap(tester, row('같이 일어나기'));
      expect(space.duty.store.wake.value.wakesTogether, isFalse);
      expect(findText('같은 근무끼리 일어났는지만 보여요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('takes an account for whom to get up with', (tester) async {
      await _open(tester, WakeMissionSheet.show, isSignedIn: false);
      expect(row('같이 일어나기'), findsNothing);
      await _tap(tester, row('깨워 줄 사람'));
      expect(find.text('로그인하고 고르기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is not there where the server knows nothing of it', (
      tester,
    ) async {
      final space = await _open(tester, WakeMissionSheet.show);
      expect(find.text('사람과 같이'), findsOneWidget);
      space.duty.help.isOffered.value = false;
      await tester.pumpAndSettle();
      expect(find.text('사람과 같이'), findsNothing);
      await closeFriends(tester);
    });

    testWidgets('is where a phone that is off is spoken of', (tester) async {
      final space = await _open(
        tester,
        WakeCheckSheet.show,
        before: (space, waking) =>
            waking.ask(space.me, _person(space, '박지우'), isAccepted: true),
      );
      final link = find.widgetWithText(RecordLink, '깨워 줄 사람');
      expect(
        tester.getTopLeft(link).dy,
        greaterThan(tester.getTopLeft(find.text('폰이 꺼져 있을 때')).dy),
      );
      expect(findText('박지우님이 깨워 주기로 했어요'), findsOneWidget);
      await _tap(tester, link);
      expect(find.byType(WakeHelperSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(WakeHelperSheet))).pop();
      space.duty.help.isOffered.value = false;
      await tester.pumpAndSettle();
      expect(link, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await closeFriends(tester);
    });
  });

  group('being asked', () {
    testWidgets('a yes goes on to the number to call', (tester) async {
      final space = await _open(
        tester,
        WakeRequestsSheet.show,
        before: (space, waking) => waking.ask(_person(space, '김서연'), space.me),
      );
      expect(findText('김서연님이 깨워 달라고 해요'), findsNWidgets(2));
      await _tap(tester, find.text('깨워 줄게요').last);
      expect(
        space.server.wake!.isAccepted(_person(space, '김서연'), space.me),
        isTrue,
      );
      expect(findText('답이 없으면 알려 드릴게요'), findsOneWidget);

      _pickFrom(tester, {'name': '서연이', 'number': '01000000000'});
      space.takeTold();
      await _tap(tester, find.text('연락처에서 고르기'));
      expect(find.text('서연이'), findsOneWidget);
      expect(find.text('010-0000-0000'), findsOneWidget);
      // The number is on this phone alone.
      expect(space.takeTold(), isEmpty);
      expect(
        space.duty.help.contacts.value.values.single,
        const WakeContact(name: '서연이', number: '010-0000-0000'),
      );

      final phone = FakeUrlLauncher.install();
      await _tap(tester, find.text('전화하기'));
      expect(phone.launches.single.url, 'tel:01000000000');
      await closeFriends(tester);
    });

    testWidgets('the number can be typed, changed and taken away', (
      tester,
    ) async {
      final space = await _open(
        tester,
        WakeRequestsSheet.show,
        before: (space, waking) =>
            waking.ask(_person(space, '김서연'), space.me, isAccepted: true),
      );
      Finder button(String label) => find.ancestor(
        of: find.text(label),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      bool works(String label) =>
          tester.widget<ButtonStyleButton>(button(label)).enabled;
      WakeContact? kept() => space.duty.help.contacts.value.values.firstOrNull;

      await _tap(tester, find.text('직접 쓰기'));
      expect(works('저장'), isFalse);
      // One without its area code reaches nobody.
      for (final (typed, isGood) in [
        ('0100', false),
        ('200-0000', false),
        ('01000000000', true),
      ]) {
        await tester.enterText(find.byType(EditableText), typed);
        await tester.pumpAndSettle();
        expect(works('저장'), isGood, reason: typed);
      }
      await _tap(tester, find.text('저장'));
      expect(kept(), const WakeContact(number: '010-0000-0000'));

      await _tap(tester, find.text('번호 바꾸기'));
      await tester.enterText(find.byType(EditableText), '');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('번호 지우기'));
      expect(kept(), isNull);
      expect(find.text('직접 쓰기'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('whoever left the contacts is where they were', (tester) async {
      await _open(
        tester,
        WakeRequestsSheet.show,
        before: (space, waking) =>
            waking.ask(_person(space, '김서연'), space.me, isAccepted: true),
      );
      _pickFrom(tester, null);
      await _tap(tester, find.text('연락처에서 고르기'));
      expect(find.text('연락처에서 고르기'), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);

      // A phone without any contacts to pick from.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _contacts,
        (call) async => throw PlatformException(code: 'missing'),
      );
      await _tap(tester, find.text('연락처에서 고르기'));
      expect(find.byType(EditableText), findsOneWidget);
      expect(findText('연락처를 열지 못했어요. 번호를 직접 써 주세요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('a no closes the sheet, and can be taken back', (tester) async {
      final space = await _open(
        tester,
        WakeRequestsSheet.show,
        before: (space, waking) => waking.ask(_person(space, '김서연'), space.me),
      );
      space.takeTold();
      await _tap(tester, find.text('거절').last);
      expect(find.byType(WakeRequestsSheet), findsNothing);
      expect(findText('거절했어요. 김서연님에게 알림은 가지 않아요'), findsOneWidget);
      expect(find.byType(WakeRequestCard), findsNothing);
      await _tap(tester, find.text('되돌리기'));
      expect(find.byType(WakeRequestCard), findsOneWidget);
      await closeFriends(tester);
      expect(space.takeTold(), isEmpty);
    });

    testWidgets('stopping is told to them, which it says', (tester) async {
      final space = await _open(
        tester,
        WakeRequestsSheet.show,
        before: (space, waking) =>
            waking.ask(_person(space, '김서연'), space.me, isAccepted: true),
      );
      await _tap(tester, find.text('그만하기'));
      expect(findText('그만하기로 했어요. 김서연님에게도 알려요'), findsOneWidget);
      final waking = space.server.wake!;
      expect(waking.told, isEmpty);
      await tester.pump(UndoWindow.time);
      await tester.pumpAndSettle();
      expect(waking.told, ['END ${_person(space, '김서연').id}']);
      await closeFriends(tester);
    });

    testWidgets('one taken back is said to be gone, without a reason', (
      tester,
    ) async {
      final space = await _open(
        tester,
        WakeRequestsSheet.show,
        before: (space, waking) => waking.ask(_person(space, '김서연'), space.me),
      );
      space.server.wake!.ask(_person(space, '김서연'), _person(space, '박지우'));
      await _tap(tester, find.text('깨워 줄게요').last);
      expect(findText('이미 없어진 부탁이에요'), findsOneWidget);
      expect(findText('깨워 달라는 부탁이 없어요'), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('says when no alert would get through', (tester) async {
      await _open(
        tester,
        WakeRequestsSheet.show,
        letsAlarmsIn: false,
        before: (space, waking) {
          waking
            ..ask(_person(space, '김서연'), space.me)
            ..ask(_person(space, '박지우'), space.me);
        },
      );
      // Before a promise it is of no concern.
      expect(findText('알림이 꺼져 있어요'), findsNothing);
      await _tap(tester, find.text('깨워 줄게요').last);
      expect(findText('알림이 꺼져 있어요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  group('a morning without an answer', () {
    testWidgets('has the call first, wherever it is seen', (tester) async {
      final space = await _open(
        tester,
        WakeRequestsSheet.show,
        now: '2026-12-09 05:33',
        before: (space, waking) {
          _isSilent(space, waking);
          waking.ask(_person(space, '박지우'), space.me);
        },
      );
      final sheet = find.byType(WakeRequestsSheet);
      Finder inSheet(Finder what) => find.descendant(of: sheet, matching: what);
      expect(
        tester
            .widgetList<WakeRequestCard>(inSheet(find.byType(WakeRequestCard)))
            .map((card) => card.request.name),
        ['김서연', '박지우'],
      );
      expect(inSheet(findText('김서연님이 아직 답이 없어요')), findsOneWidget);
      expect(
        inSheet(findText('05:30까지 답이 없었어요.\n전화로 한 번 깨워 주세요')),
        findsOneWidget,
      );
      // Without a number the way to put one in is there at once.
      _pickFrom(tester, {'name': '', 'number': '010 0000 0000'});
      await _tap(tester, inSheet(find.text('연락처에서 고르기')));
      final call = inSheet(find.widgetWithText(AppNormalButton, '전화하기'));
      final phone = FakeUrlLauncher.install();
      await _tap(tester, call);
      expect(phone.launches.single.url, 'tel:01000000000');

      // They got up after all.
      final alarm =
          space.server.wake!.phones.values.single.alarms.values.single;
      alarm.awakeAt = FakeWakeServer.instantOf('2026-12-09 05:36');
      await space.duty.help.refresh();
      await tester.pumpAndSettle();
      expect(call, findsNothing);
      expect(inSheet(findText('05:36에 일어났어요. 이제 전화하지 않아도 돼요')), findsOneWidget);
      // It is still their number.
      expect(inSheet(find.text('전화하기')), findsOneWidget);
      await closeFriends(tester);
    });

    testWidgets('is on the page about friends until it is over', (
      tester,
    ) async {
      final space = await _open(
        tester,
        (_) async {},
        now: '2026-12-09 05:33',
        before: _isSilent,
      );
      expect(findText('김서연님이 아직 답이 없어요'), findsOneWidget);
      expect(find.text('깨워 주기'), findsNothing);

      // Hours later it is one of those I promised.
      space.duty.now = dutyTime('2026-12-09 08:31');
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.byType(WakeRequestCard), findsNothing);
      expect(find.text('깨워 주기'), findsOneWidget);
      expect(findText('김서연님 전화번호를 아직 안 넣었어요'), findsOneWidget);
      space.duty.help.saveContact(
        1,
        const WakeContact(number: '010-0000-0000'),
      );
      await tester.pumpAndSettle();
      expect(findText('김서연님 · 05:30까지 답이 없었어요'), findsOneWidget);
      await _tap(tester, find.text('깨워 주기'));
      expect(find.byType(WakeRequestsSheet), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('whoever waits for their first day answers in their list', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _permissions,
      (call) async => call.method == 'requestPermissions'
          ? {for (final it in call.arguments as List) it: 1}
          : 1,
    );
    final space = await FriendSpace.open(
      before: (space) => space.server.wake!.ask(space.people['김서연']!, space.me),
    );
    space.duty.store.saveSettings(
      const DutySpaceSettings(role: DutyRole.waiting),
    );
    await pumpDutyPage(
      tester,
      const FriendListView(),
      size: const Size(390, 1600),
    );
    expect(findText('김서연님이 깨워 달라고 해요'), findsOneWidget);
    await _tap(tester, find.text('깨워 줄게요'));
    // The number is asked for right away.
    expect(find.byType(WakeRequestsSheet), findsOneWidget);
    expect(find.text('연락처에서 고르기'), findsOneWidget);
    await closeFriends(tester);
  });
}
