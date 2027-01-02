import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/small_page.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/services/diary/phone_lock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_phone_lock.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;
  late FakePhoneLock phone;

  setUp(() {
    LocalBox.storageFactory = (_) => MemoryStorage();
    phone = FakePhoneLock();
  });
  tearDown(closeDutySpace);

  final night = (role: DiaryRole.nurse, day: dutyDate('2026-12-09'));

  /// December with a page about the night of the 9th, if [isWritten].
  Future<void> open(
    WidgetTester tester,
    Widget view, {
    DutyRole role = DutyRole.nurse,
    bool isWritten = true,
    Size size = const Size(390, 3400),
  }) async {
    duty = await DutySpaceFixture.open(
      now: '2026-12-10 12:00',
      ids: role == DutyRole.nurse ? 'O D D E E O N N N O O D' : '',
      diary: MemoryPictures(),
      phoneLock: phone,
    );
    duty.store.saveSettings(DutySpaceSettings(role: role));
    if (isWritten) {
      duty.diary
        ..edit(night, {'text': '사흘 나이트 끝', 'mood': 'tired'})
        ..edit(
          (role: DiaryRole.student, day: dutyDate('2026-12-02')),
          {'text': '인계 듣기'},
        );
    }
    await pumpDutyPage(tester, Scaffold(body: view), size: size);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Leaves the app for a while, and comes back to it.
  Future<void> leaveFor(WidgetTester tester, Duration time) async {
    final lock = duty.diaryLock;
    lock.didChangeAppLifecycleState(AppLifecycleState.paused);
    duty.now = duty.now.add(time);
    lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('nothing of it is told before it is open', (tester) async {
    await open(tester, const DutyRecordsView());
    expect(find.textContaining('잠긴 일지 1장', findRichText: true), findsOneWidget);
    expect(find.byType(SmallPage), findsNothing);
    expect(find.textContaining('나이트 끝'), findsNothing);

    phone.isOwner = false;
    await tap(tester, find.text('열기'));
    expect(find.byType(SmallPage), findsNothing);
    phone.isOwner = true;
    // The locked pages themselves open it, too.
    await tap(tester, find.byType(LockedPages));
    expect(find.byType(SmallPage), findsOneWidget);
    expect(find.text('열기'), findsNothing);
    expect(findText('앱을 떠나고 1분 뒤 자동 잠금'), findsOneWidget);

    await leaveFor(tester, const Duration(minutes: 2));
    expect(find.byType(SmallPage), findsNothing);
  });

  for (final role in [DutyRole.student, DutyRole.nurse]) {
    testWidgets('where no page is, none is locked for a ${role.name}', (
      tester,
    ) async {
      final isNurse = role == DutyRole.nurse;
      await open(
        tester,
        isNurse ? const DutyRecordsView() : const CalendarView(),
        role: role,
        isWritten: false,
      );
      // All there is was written in another month, and as a nurse.
      duty.diary.edit(
        (role: DiaryRole.nurse, day: dutyDate('2026-11-09')),
        {'text': '지난달'},
      );
      await leaveFor(tester, const Duration(minutes: 2));
      expect(duty.diaryLock.isLocked, isTrue);
      expect(find.byType(LockedPages), findsNothing);
      expect(findText('아직 쓴 날 없음'), findsOneWidget);
      expect(find.textContaining('0장'), findsNothing);
      // A nurse has those of the month before.
      expect(find.text('열기'), isNurse ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a page opens after its owner was there', (tester) async {
    await open(tester, const DutyRecordsView());
    phone.isOwner = false;
    await tap(tester, find.text('펼쳐 보기'));
    expect(find.byType(DiaryPageSheet), findsNothing);
    phone.isOwner = true;
    await tap(tester, find.text('펼쳐 보기'));
    expect(find.byType(DiaryPaper), findsOneWidget);
    expect(phone.asked, 2);
  });

  testWidgets('the first page asks for nobody, and stays open', (tester) async {
    await open(tester, const DutyRecordsView(), isWritten: false);
    expect(find.byType(LockedPages), findsNothing);
    await tap(tester, find.text('쓰기'));
    await tap(tester, find.text('뿌듯해'));
    expect(find.byType(DiaryPaper), findsOneWidget);
    await tap(tester, find.text('완료'));
    expect(find.byType(SmallPage), findsOneWidget);
    expect(phone.asked, 0);
  });

  testWidgets('an open page asks again after a while away', (tester) async {
    await open(
      tester,
      const DutyRecordsView(),
      size: const Size(390, 1500),
      isWritten: false,
    );
    duty.diary.edit(night, {'text': '사흘 나이트 끝'});
    unawaited(
      DiaryPageSheet.show(tester.element(find.byType(DutyRecordsView)), night),
    );
    await tester.pumpAndSettle();
    expect(phone.asked, 1);

    await leaveFor(tester, const Duration(seconds: 30));
    expect(find.byType(DiaryPaper), findsOneWidget);
    expect(phone.asked, 1);

    phone.isOwner = false;
    await leaveFor(tester, const Duration(minutes: 2));
    expect(phone.asked, 2);
    expect(find.byType(DiaryPaper), findsNothing);
    expect(find.text('잠긴 일지'), findsWidgets);
    phone.isOwner = true;
    await tap(tester, find.text('Face ID로 열기'));
    expect(find.byType(DiaryPaper), findsOneWidget);
    expect(find.text('사흘 나이트 끝'), findsOneWidget);
  });

  testWidgets('the sheet of a day keeps it to itself', (tester) async {
    await open(tester, const DutyCalendarView(), size: const Size(390, 1500));
    unawaited(
      DutyDaySheet.show(
        tester.element(find.byType(DutyCalendarView)),
        night.day,
      ),
    );
    await tester.pumpAndSettle();
    expect(findText('잠긴 일지'), findsOneWidget);
    expect(find.textContaining('나이트 끝'), findsNothing);
    await tap(
      tester,
      find.descendant(of: find.byType(DutyDaySheet), matching: find.text('열기')),
    );
    expect(find.byType(DiaryPaper), findsOneWidget);
    await tap(tester, find.text('완료'));
    expect(findText('사흘 나이트 끝'), findsOneWidget);

    // One that is still to be written has nothing to hide.
    duty.diaryLock.isOpen.value = false;
    await tap(tester, find.byTooltip('전날'));
    expect(findText('아직 쓴 글 없음'), findsOneWidget);
  });

  testWidgets('a student’s day keeps it to itself', (tester) async {
    await open(
      tester,
      const CalendarView(),
      role: DutyRole.student,
      size: const Size(390, 1500),
    );
    duty.calendar.selectDay(dutyDate('2026-12-02'));
    await tester.pumpAndSettle();
    expect(findText('잠긴 일지'), findsNWidgets(2));
    expect(find.textContaining('인계'), findsNothing);
    await tap(tester, find.text('열기'));
    expect(findText('인계 듣기'), findsWidgets);
  });

  testWidgets('it can be turned off, by its owner', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, const DutyRecordsView());
    await tap(tester, find.text('열기'));
    final row = find.semantics.byLabel(RegExp('Face ID로 열기'));
    expect(row, findsOne);

    phone.isOwner = false;
    await tap(tester, findText('Face ID로 열기'));
    expect(duty.diaryLock.isOn.value, isTrue);
    phone.isOwner = true;
    await tap(tester, findText('Face ID로 열기'));
    expect(duty.diaryLock.isOn.value, isFalse);
    expect(findText('잠금 없음'), findsOneWidget);

    await leaveFor(tester, const Duration(hours: 2));
    expect(find.byType(SmallPage), findsOneWidget);
    await tap(tester, findText('Face ID로 열기'));
    expect(duty.diaryLock.isOn.value, isTrue);
    handle.dispose();
  });

  testWidgets('leads to Face ID after it was refused', (tester) async {
    var openedSettings = 0;
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      permissions,
      (call) async {
        if (call.method == 'openAppSettings') openedSettings++;
        return true;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        permissions,
        null,
      ),
    );
    phone.has = UnlockWay.faceOff;
    await open(tester, const DutyRecordsView());
    expect(findText('기기 암호로 열기'), findsOneWidget);
    expect(findText('Face ID로 바로 열기'), findsOneWidget);
    await tap(tester, find.text('설정'));
    expect(openedSettings, 1);

    phone.has = UnlockWay.face;
    await leaveFor(tester, const Duration(seconds: 20));
    expect(findText('Face ID로 바로 열기'), findsNothing);
    expect(findText('Face ID로 열기'), findsOneWidget);
  });

  testWidgets('a phone without a lock says so', (tester) async {
    phone.has = null;
    await open(tester, const DutyRecordsView());
    expect(find.byType(SmallPage), findsOneWidget);
    expect(findText('기기의 화면 잠금을 켜면 일지도 잠금'), findsOneWidget);
  });

  testWidgets('goes by the name the phone has for it', (tester) async {
    phone.has = UnlockWay.finger;
    await open(tester, const DutyRecordsView());
    expect(findText('지문으로 열기'), findsOneWidget);
    // The finger was taken off the phone meanwhile.
    phone.has = UnlockWay.screen;
    await leaveFor(tester, const Duration(minutes: 2));
    expect(findText('화면 잠금으로 열기'), findsOneWidget);
  });
}
