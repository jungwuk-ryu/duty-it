import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/duty_palette.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_layers_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_brushes.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_invitation.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_settings_group.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_type_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_types_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/modules/duty/widgets/records/export_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/off_quota_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/payslip_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/wage_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/wish_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/friend_line.dart';
import '../../../helpers/shown_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  Finder spoken(String text) => find.bySemanticsLabel(RegExp(text));

  /// Opens a sheet over an empty page.
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) show, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
  }) async {
    late BuildContext page;
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    unawaited(show(page));
    await tester.pumpAndSettle();
  }

  /// Lets a snack bar show for its time and go.
  Future<void> waitOutSnackbar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byType(GetSnackBar), findsNothing);
  }

  group('the invitation', () {
    testWidgets('puts the roster in the calendar, and takes it back', (
      tester,
    ) async {
      final duty = await DutySpaceFixture.open();
      await pumpDutyPage(tester, const Column(children: [DutyInvitation()]));
      await tester.tap(find.byType(DutyInvitation));
      await tester.pumpAndSettle();
      expect(duty.store.settings.value.role, DutyRole.nurse);
      expect(duty.store.settings.value.opensFirst, isTrue);
      expect(duty.tabs.opened, [MainViewController.calendar]);
      expect(findTextContaining('병원에서 일하세요?'), findsNothing);
      expect(findText('캘린더에 근무표가 들어왔어요'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(duty.store.settings.value.role, isNull);
      expect(findTextContaining('병원에서 일하세요?'), findsOneWidget);
      await waitOutSnackbar(tester);
    });

    testWidgets('goes for good once sent away', (tester) async {
      final duty = await DutySpaceFixture.open();
      await pumpDutyPage(tester, const Column(children: [DutyInvitation()]));
      await tester.tap(find.byTooltip('다시 보지 않기'));
      await tester.pumpAndSettle();
      expect(findTextContaining('병원에서 일하세요?'), findsNothing);
      expect(duty.store.settings.value.role, isNull);
      expect(duty.store.hidesInvitation.value, isTrue);
    });

    testWidgets('is not for those who said what they do', (tester) async {
      final duty = await DutySpaceFixture.open();
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
      await pumpDutyPage(tester, const Column(children: [DutyInvitation()]));
      expect(findTextContaining('병원에서 일하세요?'), findsNothing);
    });

    /// The line as a student sees it on [day].
    Future<DutySpaceFixture> asStudent(WidgetTester tester, String day) async {
      final duty = await DutySpaceFixture.open(now: '$day 12:00');
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
      await pumpDutyPage(tester, const Column(children: [DutyInvitation()]));
      return duty;
    }

    final question = findTextContaining('병원에 합격했나요?');

    for (final (day, isAsked) in [
      ('2027-02-20', false),
      ('2027-02-21', true),
      ('2027-04-30', true),
      ('2027-05-01', false),
    ]) {
      testWidgets(
        'asks a student ${isAsked ? 'whether they have a hospital' : 'nothing'}'
        ' on $day',
        (tester) async {
          await asStudent(tester, day);
          expect(question, isAsked ? findsOneWidget : findsNothing);
        },
      );
    }

    testWidgets('lets a student say where they are now', (tester) async {
      final duty = await asStudent(tester, '2027-03-02');
      await tester.tap(question);
      await tester.pumpAndSettle();
      await tester.tap(findText('발령 대기'));
      await tester.pumpAndSettle();
      expect(duty.store.settings.value.role, DutyRole.waiting);
      expect(question, findsNothing);
      await waitOutSnackbar(tester);
    });

    testWidgets('asks a student once each spring', (tester) async {
      final duty = await asStudent(tester, '2027-03-02');
      await tester.tap(question);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(DutyRoleSheet))).pop();
      await tester.pumpAndSettle();
      expect(duty.store.settings.value.role, DutyRole.student);
      expect(question, findsNothing);

      duty.now = dutyTime('2028-03-02 12:00');
      await tester.pumpWidget(const SizedBox());
      await pumpDutyPage(tester, const Column(children: [DutyInvitation()]));
      expect(question, findsOneWidget);
      await tester.tap(find.byTooltip('올해는 그만 보기'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(duty.store.askedStudentIn.value, 2028);
      expect(duty.store.settings.value.role, DutyRole.student);
    });
  });

  testWidgets('a role other than a nurse’s leaves the calendar as it is', (
    tester,
  ) async {
    final duty = await DutySpaceFixture.open();
    await open(tester, DutyRoleSheet.show);
    await tester.tap(findText('간호학생'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyRoleSheet), findsNothing);
    expect(duty.store.settings.value.role, DutyRole.student);
    expect(duty.store.settings.value.opensFirst, isFalse);
    expect(duty.tabs.opened, isEmpty);
    expect(findText('간호학생 화면으로 바꿨어요'), findsOneWidget);
    await waitOutSnackbar(tester);
  });

  testWidgets('who came for a roster lands on it as a nurse', (tester) async {
    final duty = await DutySpaceFixture.open();
    await open(tester, DutyRoleSheet.show);
    await tester.tap(findText('간호사'));
    await tester.pumpAndSettle();
    expect(duty.store.settings.value.role, DutyRole.nurse);
    expect(duty.store.settings.value.opensFirst, isTrue);
    expect(duty.tabs.opened, [MainViewController.calendar]);
    expect(findText('간호사 화면으로 바꿨어요'), findsOneWidget);
    await waitOutSnackbar(tester);
  });

  testWidgets('who only says who they are stays where they are', (
    tester,
  ) async {
    final duty = await DutySpaceFixture.open();
    await open(
      tester,
      (context) => DutyRoleSheet.show(context, staysHere: true),
    );
    await tester.tap(findText('간호사'));
    await tester.pumpAndSettle();
    expect(duty.store.settings.value.role, DutyRole.nurse);
    expect(duty.tabs.opened, isEmpty);
    await waitOutSnackbar(tester);

    // The same again changes nothing, and says nothing.
    await tester.pumpWidget(const SizedBox());
    await open(tester, DutyRoleSheet.show);
    await tester.tap(findText('간호사'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyRoleSheet), findsNothing);
    expect(find.byType(GetSnackBar), findsNothing);
    expect(duty.tabs.opened, isEmpty);
  });

  group('adding', () {
    Future<void> openSheet(WidgetTester tester) => open(
      tester,
      (context) => DutyAddSheet.show(
        context,
        visit: const AssistantVisit(screen: 'CALENDAR'),
      ),
    );

    testWidgets('leads to painting', (tester) async {
      final duty = await DutySpaceFixture.open();
      await openSheet(tester);
      // Nobody is signed in, so there is no assistant to ask, and nobody who
      // has not said who they are decorates.
      expect(findText('AI 콩이에게 물어보기'), findsNothing);
      expect(findText('친구 추가'), findsNothing);
      expect(findText('달력 꾸미기'), findsNothing);
      await tester.tap(findText('손가락으로 칠하기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyAddSheet), findsNothing);
      expect(duty.space.isPainting.value, isTrue);
    });

    testWidgets('leads to decorating the calendar', (tester) async {
      final duty = await DutySpaceFixture.open();
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      duty.tabs.pageIndex.value = MainViewController.dutyRecords;
      await openSheet(tester);
      await tapDown(tester, findText('달력 꾸미기'));
      expect(find.byType(DutyAddSheet), findsNothing);
      expect(duty.decor.isOn.value, isTrue);
      expect(duty.tabs.opened, [MainViewController.dutyCalendar]);
    });

    testWidgets('leads to the friends, with an account or for one', (
      tester,
    ) async {
      late FriendLine line;
      late FakePerson me;
      final duty = await DutySpaceFixture.open(
        friends: (now) {
          final server = FakeFriendServer(now: now);
          me = server.add('나');
          return line = FriendLine(server);
        },
      );
      await openSheet(tester);
      await tapDown(tester, findText('친구 추가'));
      expect(find.byType(AddFriendSheet), findsNothing);
      expect(duty.tabs.opened, [MainViewController.dutyFriends]);

      duty.signIn(line, me);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await openSheet(tester);
      await tapDown(tester, findText('친구 추가'));
      expect(find.byType(DutyAddSheet), findsNothing);
      expect(find.byType(AddFriendSheet), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('days to ask off are marked one tap each', (tester) async {
    final duty = await DutySpaceFixture.open();
    final january = dutyDate('2027-01-01');
    await open(tester, (context) => WishSheet.show(context, january));
    await tester.tap(spoken('^1월 9일'));
    await tester.tap(spoken('^1월 1일 .*신정'));
    await tester.pumpAndSettle();
    expect(duty.store.roster.value.wishes, {january, dutyDate('2027-01-09')});
    await tester.tap(spoken('^1월 1일 .*신정'));
    await tester.pumpAndSettle();
    expect(duty.store.roster.value.wishes, {dutyDate('2027-01-09')});

    expect(findText('남은 날 표시'), findsOneWidget);
    await tapDown(tester, find.text('병동 신청 마감일'));
    await tester.tap(find.text('20').last);
    await tester.tap(find.text('선택'));
    await tester.pumpAndSettle();
    expect(duty.store.wishDeadlines[january], dutyDate('2026-12-20'));
    expect(findText('12월 20일 (일)'), findsOneWidget);
    await tapDown(tester, find.byTooltip('마감일 지우기'));
    expect(duty.store.wishDeadlines, isEmpty);
  });

  testWidgets('the way to work tells when to get up and leave', (tester) async {
    final duty = await DutySpaceFixture.open();
    await open(tester, DutyTimingSheet.show);
    expect(findText('데이 날 05:20 기상 · 06:20 출발'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.tap(find.byIcon(Icons.remove_rounded).at(1));
    await tester.pumpAndSettle();
    expect(findText('데이 날 05:20 기상 · 06:15 출발'), findsOneWidget);
    // Nothing is known until it is said.
    expect(duty.store.timing.value.knowsCommute, isFalse);
    await tester.tap(find.text('이대로 쓰기'));
    await tester.pumpAndSettle();
    expect(duty.store.timing.value.commuteMinutes, 45);
    expect(duty.store.timing.value.prepareMinutes, 55);
  });

  group('the duties of the ward', () {
    testWidgets('take one more from an idea', (tester) async {
      final duty = await DutySpaceFixture.open();
      await open(tester, DutyTypesSheet.show, size: const Size(390, 1600));
      expect(find.text('07:00–15:00 · 8시간'), findsOneWidget);
      await tester.tap(find.text('근무 종류 추가'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('추가하기'));
      await tester.pumpAndSettle();
      expect(find.text('근무표에 적힌 글자를 넣어주세요'), findsOneWidget);

      await tester.tap(find.text('더블 근무'));
      await tester.pumpAndSettle();
      expect(find.text('근무표에 적힌 글자를 넣어주세요'), findsNothing);
      await tester.tap(find.text('추가하기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyTypeSheet), findsNothing);
      final mine = duty.store.roster.value.types.values.singleWhere(
        (type) => !type.isBuiltIn,
      );
      expect(mine.name, '더블 근무');
      expect(find.text('07:00–23:00 · 16시간'), findsOneWidget);
      expect(find.text('더블 근무'), findsOneWidget);
    });

    testWidgets('keep their letters apart', (tester) async {
      final duty = await DutySpaceFixture.open();
      await open(tester, DutyTypeSheet.create, size: const Size(390, 1600));
      await tester.enterText(find.byType(TextField).first, 'D');
      await tester.enterText(find.byType(TextField).at(1), '상근');
      await tester.tap(find.text('낮 근무'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('추가하기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyTypeSheet), findsOneWidget);
      expect(find.text("'데이'에서 이미 쓰는 글자예요"), findsOneWidget);
      expect(
        duty.store.roster.value.types.values.where((type) => !type.isBuiltIn),
        isEmpty,
      );
    });

    testWidgets('are changed, put away and taken up again', (tester) async {
      final duty = await DutySpaceFixture.open(ids: 'T sk');
      final sick = find.text(DutyType.builtInById['sk']!.name).last;
      await open(tester, DutyTypesSheet.show, size: const Size(390, 1600));
      await tester.tap(find.text(DutyType.builtInById['T']!.name).last);
      await tester.pumpAndSettle();
      // One of the six that every roster has stays.
      expect(find.text('더는 안 쓰기'), findsNothing);
      await tester.enterText(find.byType(TextField).at(2), '0830');
      await tester.pumpAndSettle();
      await tester.tap(find.text('저장하기'));
      await tester.pumpAndSettle();
      expect(duty.store.roster.value.types['T']!.startMinute, 8 * 60 + 30);

      await tester.tap(sick);
      await tester.pumpAndSettle();
      expect(find.text('지우기'), findsNothing);
      await tester.tap(find.text('더는 안 쓰기'));
      await tester.pumpAndSettle();
      expect(duty.store.roster.value.types['sk']!.archived, isTrue);
      expect(find.text('더는 안 쓰는 근무'), findsOneWidget);
      // The day keeps it.
      expect(duty.dutyOn('2026-12-02'), 'sk');
      await tester.tap(sick);
      await tester.pumpAndSettle();
      await tester.tap(find.text('다시 쓰기'));
      await tester.pumpAndSettle();
      expect(duty.store.roster.value.types['sk']!.archived, isFalse);
    });

    DutyType ownOne(DutySpaceFixture duty) {
      const type = DutyType(
        id: 'mine0001',
        letter: 'M',
        name: '미드',
        kind: DutyKind.day,
        startMinute: 9 * 60,
        endMinute: 17 * 60,
      );
      duty.store
        ..saveType(type)
        ..setDuties({
          dutyDate('2026-12-03'): type.id,
          dutyDate('2026-12-04'): type.id,
        });
      return type;
    }

    testWidgets('somebody made are thrown out with their days', (tester) async {
      final duty = await DutySpaceFixture.open(ids: 'D D');
      ownOne(duty);
      await open(tester, DutyTypesSheet.show, size: const Size(390, 1600));
      // Only what somebody made can go.
      expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
      await tester.tap(find.byTooltip('미드 지우기'));
      await tester.pumpAndSettle();
      expect(findText('‘미드’를 지울까요?'), findsOneWidget);
      expect(findTextContaining('2일이 빈칸'), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(duty.dutyOn('2026-12-03'), 'mine0001');

      await tester.tap(find.byTooltip('미드 지우기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2일과 함께 지우기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyTypesSheet), findsOneWidget);
      expect(find.text('미드'), findsNothing);
      expect(duty.dutyOn('2026-12-03'), isNull);
      expect(duty.dutyOn('2026-12-01'), 'D');
    });

    testWidgets('can be put away or thrown out where they are changed', (
      tester,
    ) async {
      final duty = await DutySpaceFixture.open(ids: 'D D');
      final type = ownOne(duty);
      await open(
        tester,
        (context) => DutyTypeSheet.edit(context, type),
        size: const Size(390, 1600),
      );
      expect(find.text('더는 안 쓰기'), findsOneWidget);
      await tester.tap(find.text('지우기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2일과 함께 지우기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyTypeSheet), findsNothing);
      expect(duty.store.roster.value.types.containsKey(type.id), isFalse);
    });

    testWidgets('wear the color they are given', (tester) async {
      final duty = await DutySpaceFixture.open(ids: 'D D');
      final type = ownOne(duty);
      await open(tester, DutyTypesSheet.show, size: const Size(390, 1600));
      Future<void> pick(String color) async {
        await tester.tap(find.text('미드'));
        await tester.pumpAndSettle();
        await tester.tap(spoken('^$color'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('저장하기'));
        await tester.pumpAndSettle();
      }

      await pick('분홍');
      expect(duty.store.roster.value.types[type.id]!.color, 'pink');
      // And back to the one of their kind.
      await pick('기본색');
      expect(duty.store.roster.value.types[type.id]!.color, isNull);
    });

    testWidgets('everyone has take all of their kind along', (tester) async {
      final duty = await DutySpaceFixture.open(ids: 'N N');
      duty.store.saveType(DutyType.builtInById['N']!.wearing('purple'));
      late DutyColors colors;
      await pumpDutyPage(
        tester,
        Builder(
          builder: (context) {
            colors = DutyColors.of(context);
            return const SizedBox.expand();
          },
        ),
      );
      final purple = DutyPalette.toneOf('purple', isDark: false)!;
      expect(colors.toneOf(DutyKind.night), purple);
      expect(colors.toneOf(DutyKind.day), DutyColors.light.day);
      duty.store.saveType(DutyType.builtInById['N']!);
      await tester.pumpAndSettle();
      expect(colors.toneOf(DutyKind.night), DutyColors.light.night);
    });

    testWidgets('ask about a letter this phone was never told of', (
      tester,
    ) async {
      final duty = await DutySpaceFixture.open(ids: 'zz9');
      await open(tester, DutyTypesSheet.show, size: const Size(390, 1600));
      expect(find.text('무슨 근무인지 알려주세요'), findsOneWidget);
      expect(find.text('근무표에 1칸'), findsOneWidget);
      await tester.tap(find.text('근무표에 1칸'));
      await tester.pumpAndSettle();
      expect(find.text('어떤 근무인지 한 번만 알려주세요'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'M');
      await tester.enterText(find.byType(TextField).at(1), '미드');
      await tester.tap(find.text('낮 근무'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('저장하기'));
      await tester.pumpAndSettle();
      expect(
        duty.store.roster.value.typeOn(dutyDate('2026-12-01'))!.kind,
        DutyKind.day,
      );
      expect(find.text('무슨 근무인지 알려주세요'), findsNothing);
    });
  });

  group('the paint tray', () {
    testWidgets('holds a brush for each duty and an eraser', (tester) async {
      final duty = await DutySpaceFixture.open();
      duty.space.startPainting(brush: 'N');
      await pumpDutyPage(tester, const PaintTray());
      final brushes = tester.widgetList<DutyBrush>(find.byType(DutyBrush));
      expect(brushes.map((brush) => brush.type?.id), containsAll(['D', 'O']));
      expect(brushes.where((brush) => brush.isSelected).single.type!.id, 'N');
      await tester.tap(spoken('^이브닝'));
      await tester.pumpAndSettle();
      expect(duty.space.brush.value, 'E');
      await tester.tap(spoken('^지우개'));
      await tester.pumpAndSettle();
      expect(duty.space.brush.value, isNull);
    });

    testWidgets('changes a duty that is held', (tester) async {
      final duty = await DutySpaceFixture.open();
      const type = DutyType(
        id: 'mine0001',
        letter: 'M',
        name: '미드',
        kind: DutyKind.leave,
      );
      duty.store.saveType(type);
      duty.space.startPainting(brush: type.id);
      await pumpDutyPage(
        tester,
        const PaintTray(),
        size: const Size(700, 1600),
      );
      duty.space.paintDay(dutyDate('2026-12-03'));
      duty.space.paintDay(dutyDate('2026-12-04'));
      await tester.pumpAndSettle();
      await tester.longPress(spoken('^미드'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('지우기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2일과 함께 지우기'));
      await tester.pumpAndSettle();
      expect(duty.space.brush.value, isNot(type.id));
      // A step back does not bring back a duty that is gone.
      duty.space.undo();
      expect(duty.dutyOn('2026-12-03'), isNull);
      expect(duty.dutyOn('2026-12-04'), isNull);
    });

    testWidgets('undoes and ends', (tester) async {
      final duty = await DutySpaceFixture.open();
      duty.space.startPainting(brush: 'N');
      await pumpDutyPage(tester, const PaintTray());
      final undo = find.widgetWithIcon(IconButton, Icons.undo_rounded);
      expect(tester.widget<IconButton>(undo).onPressed, isNull);
      duty.space.paintDay(dutyDate('2026-12-03'));
      await tester.pumpAndSettle();
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(duty.dutyOn('2026-12-03'), isNull);
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();
      expect(duty.space.isPainting.value, isFalse);
    });

    testWidgets('takes up a duty made on the way', (tester) async {
      final duty = await DutySpaceFixture.open();
      duty.space.startPainting();
      await pumpDutyPage(
        tester,
        const PaintTray(),
        size: const Size(390, 1600),
      );
      await tapDown(tester, find.byTooltip('근무 종류 추가'));
      await tester.tap(find.text('더블 근무'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('추가하기'));
      await tester.pumpAndSettle();
      expect(
        duty.store.roster.value.types[duty.space.brush.value]!.name,
        '더블 근무',
      );
    });
  });

  testWidgets('what else the calendar shows is chosen in one place', (
    tester,
  ) async {
    final duty = await DutySpaceFixture.open();
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await open(tester, CalendarLayersSheet.show);
    await tester.tap(find.text('점만'));
    await tester.pumpAndSettle();
    expect(duty.store.nameLines.value, 0);
    expect(findText('점으로만 표시'), findsOneWidget);
    // Whose events they are only matters once there are some.
    expect(duty.calendar.layers.any, isFalse);
    expect(find.text('북마크만 보기'), findsNothing);
    await tapDown(tester, find.text(CalendarLayer.jobs.label));
    expect(duty.calendar.layers.contains(CalendarLayer.jobs), isTrue);
    // Without an account as well, a roster is not buried under everything.
    expect(duty.calendar.showsBookmarksOnly, isTrue);
    await tapDown(tester, find.text('북마크만 보기'));
    expect(duty.calendar.showsBookmarksOnly, isFalse);
  });

  group('the settings', () {
    testWidgets('ask only one thing of those who are no nurses', (
      tester,
    ) async {
      final duty = await DutySpaceFixture.open();
      await pumpDutyPage(
        tester,
        const SingleChildScrollView(child: DutySettingsGroup()),
      );
      expect(find.text('내 화면'), findsOneWidget);
      expect(find.text('근무 종류'), findsNothing);
      await tester.tap(find.text('내 화면'));
      await tester.pumpAndSettle();
      await tester.tap(findText('간호사'));
      await tester.pumpAndSettle();
      expect(duty.store.settings.value.role, DutyRole.nurse);
      expect(duty.store.settings.value.opensFirst, isTrue);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.tap(find.text('앱을 열면 근무표부터'));
      await tester.pumpAndSettle();
      expect(duty.store.settings.value.opensFirst, isFalse);
      expect(duty.store.settings.value.role, DutyRole.nurse);
    });

    testWidgets('speak of no roster to those who have none', (tester) async {
      final duty = await DutySpaceFixture.open(ids: '');
      await pumpDutyPage(
        tester,
        const SingleChildScrollView(child: DutySettingsGroup()),
      );
      for (final (role, title) in [
        (DutyRole.student, '캘린더'),
        (DutyRole.waiting, '캘린더'),
        (DutyRole.nurse, '근무표'),
      ]) {
        duty.store.saveSettings(DutySpaceSettings(role: role));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget, reason: role.name);
        expect(
          find.textContaining('근무표'),
          role == DutyRole.nurse ? findsWidgets : findsNothing,
        );
      }
    });
  });

  testWidgets('the records are shared as a file with a name', (tester) async {
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(share, (
      call,
    ) async {
      calls.add(call);
      return 'dev.fluttercommunity.plus/share/dismissed';
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        share,
        null,
      ),
    );
    await DutySpaceFixture.open(ids: 'D D E');
    await open(
      tester,
      (context) => ExportSheet.show(
        context,
        from: dutyDate('2026-12-01'),
        to: dutyDate('2026-12-31'),
      ),
    );
    expect(find.text('2026년 12월 기록 저장하기'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('근무만'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.byType(ExportSheet), findsNothing);
    final arguments = calls.single.arguments as Map;
    expect(arguments['subject'], '듀잇 근무표 2026년 12월');
    expect(
      (arguments['paths'] as List).single,
      endsWith('듀잇 근무표 2026년 12월.csv'),
    );
  });

  final december = dutyDate('2026-12-01');
  for (final (name, show) in <(String, Future<void> Function(BuildContext))>[
    ('role', DutyRoleSheet.show),
    ('wish', (context) => WishSheet.show(context, dutyDate('2027-01-01'))),
    ('timing', DutyTimingSheet.show),
    ('types', DutyTypesSheet.show),
    ('new type', DutyTypeSheet.create),
    (
      'standby type',
      (context) => DutyTypeSheet.edit(
        context,
        const DutyType(
          id: 'c1',
          letter: '콜',
          name: '콜 대기',
          kind: DutyKind.call,
          startMinute: 18 * 60,
          endMinute: 8 * 60,
        ),
      ),
    ),
    ('layers', CalendarLayersSheet.show),
    ('calendar link', CalendarLinkSheet.show),
    ('wage', (context) => WageSheet.show(context, december)),
    ('payslip', (context) => PayslipSheet.show(context, december)),
    ('quota', (context) => OffQuotaSheet.show(context, december)),
    (
      'export',
      (context) =>
          ExportSheet.show(context, from: december, to: dutyDate('2026-12-31')),
    ),
    (
      'add',
      (context) => DutyAddSheet.show(
        context,
        visit: const AssistantVisit(screen: 'CALENDAR'),
      ),
    ),
  ]) {
    testWidgets('the $name sheet fits small screens and large text', (
      tester,
    ) async {
      for (final (size, scale, dark) in [
        (const Size(320, 568), 1.0, false),
        (const Size(360, 780), 2.0, true),
        (const Size(390, 844), 3.1, false),
      ]) {
        await DutySpaceFixture.open(ids: 'D D E E O N N N O O E');
        await open(tester, show, size: size, textScale: scale, isDark: dark);
        expect(tester.takeException(), isNull, reason: '$name $size $scale');
        await tester.pumpWidget(const SizedBox());
        closeDutySpace();
      }
    });
  }
}
