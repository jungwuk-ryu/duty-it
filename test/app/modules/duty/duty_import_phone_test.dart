import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/duty/views/duty_import_view.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_day_card.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/shown_text.dart';

final _november = DateTime(2026, 11);
final _december = DateTime(2026, 12);
const _thirty = 'DDEENNOODDEOONNOODDDEEOONNOODD';
const _full = 'DDENNOODDEEOONNNOODDDOEEVOONNOO';

/// Bringing in duties that are in the phone's calendar.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  late DutySpaceFixture duty;
  late FakeSignMemory memory;
  late ImportVisit visit;
  late int settingsOpened;

  setUp(() {
    memory = FakeSignMemory();
    settingsOpened = 0;
  });

  Future<DutyImportController> open(
    WidgetTester tester, {
    String ids = '',
    ImportSource source = ImportSource.phone,
    ImportDraft? resumed,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
  }) async {
    duty = await DutySpaceFixture.open(ids: ids);
    visit = ImportVisit(resumed: resumed, source: source);
    await pumpDutyPage(
      tester,
      const Text('home'),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    final controller = Get.put(
      DutyImportController(
        visit: visit,
        picker: FakePicker(),
        captures: FakeCaptures(const []),
        memory: memory,
        openSettings: () async {
          settingsOpened++;
          return true;
        },
      ),
    );
    Get.to<void>(() => const DutyImportView());
    await tester.pumpAndSettle();
    return controller;
  }

  Finder button(String text) => find.widgetWithText(AppNormalButton, text);
  Finder cell(String spoken) => find.bySemanticsLabel(RegExp('^$spoken'));
  Future<void> search(WidgetTester tester) async {
    await tester.tap(button('캘린더에서 찾기'));
    await tester.pumpAndSettle();
  }

  testWidgets('finds the duties, shows them and brings them in', (
    tester,
  ) async {
    await open(tester);
    duty.phoneCalendar.events = [
      ...phoneEventsOf(_november, _thirty, names: {'D': '데이'}),
      ...phoneEventsOf(_december, _full, names: {'D': '데이'}),
      phoneEvent('치과', DateTime(2026, 12, 9), hours: '10:00-11:00'),
    ];
    expect(findText('제목과 날짜만 봐요. 메모와 장소는 읽지 않아요'), findsOneWidget);
    // It is allowed already, so nothing will be asked for.
    expect(findText('폰이 캘린더를 봐도 되는지 한 번 물어봐요'), findsNothing);

    await search(tester);
    expect(findText('이렇게 옮길게요'), findsWidgets);
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(cell('12월 1일 \\(화\\), 데이'), findsOneWidget);
    // There is no picture to look at.
    expect(find.textContaining('비교하기'), findsNothing);
    expect(find.text('다른 달이에요'), findsNothing);

    await tester.tap(button('2달 61칸 옮기기'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(duty.dutyOn('2026-11-05'), 'N');
    expect(duty.dutyOn('2026-12-09'), 'D');
    expect(visit.result!.before, hasLength(61));
  });

  testWidgets('asks for the calendar first, and for the settings after a no', (
    tester,
  ) async {
    final controller = await open(tester);
    duty.phoneCalendar
      ..isAllowed = false
      ..willAllow = false
      ..events = phoneEventsOf(_december, _full);
    controller.usePhone();
    await tester.pumpAndSettle();
    expect(findText('폰이 캘린더를 봐도 되는지 한 번 물어봐요'), findsOneWidget);

    await search(tester);
    expect(duty.phoneCalendar.asked, 1);
    expect(findTextContaining('캘린더를 볼 수 없게 되어 있어요'), findsOneWidget);
    await tester.tap(button('설정에서 허락하기'));
    await tester.pumpAndSettle();
    expect(settingsOpened, 1);
    expect(duty.phoneCalendar.asked, 1);

    // Back from there, with a yes.
    duty.phoneCalendar.isAllowed = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(findTextContaining('캘린더를 볼 수 없게 되어 있어요'), findsNothing);
    await search(tester);
    expect(button('31칸 옮기기'), findsOneWidget);
  });

  testWidgets('says so when there is nothing, and leads to pictures', (
    tester,
  ) async {
    await open(tester);
    duty.phoneCalendar.events = [phoneEvent('치과', _december)];
    await search(tester);
    expect(findTextContaining('근무를 찾지 못했어요'), findsOneWidget);
    expect(visit.left, isNull);

    await tapDown(tester, find.text('캡처로 옮겨오기'));
    expect(button('캡처 고르기'), findsOneWidget);
    expect(findTextContaining('근무를 찾지 못했어요'), findsNothing);
    // Back to where this visit began, then out.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(button('캘린더에서 찾기'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('is found from the page about pictures too', (tester) async {
    await open(tester, source: ImportSource.captures);
    expect(button('캡처 고르기'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('폰 캘린더에서 찾기'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.tap(find.text('폰 캘린더에서 찾기'));
    await tester.pumpAndSettle();
    expect(button('캘린더에서 찾기'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(button('캡처 고르기'), findsOneWidget);
  });

  testWidgets('asks what an unknown title stands for, once', (tester) async {
    await open(tester);
    duty.phoneCalendar.events = phoneEventsOf(
      _december,
      _full,
      names: {'N': 'NC'},
    );
    await search(tester);
    expect(findText('이 제목은 어떤 근무예요?'), findsWidgets);
    expect(find.text('NC'), findsOneWidget);
    expect(find.text('7칸에 있어요'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^나이트$')));
    await tester.pumpAndSettle();
    expect(find.text('나이트로 읽을게요'), findsOneWidget);
    await tester.tap(button('달력으로 확인하기'));
    await tester.pumpAndSettle();
    await tester.tap(button('31칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-12-04'), 'N');
    expect(
      memory.known.answerFor(const WrittenSign('nc'), isUsable: (_) => true),
      const SignAnswer.duty('N'),
    );
  });

  testWidgets('leaves a day that says two things to the person', (
    tester,
  ) async {
    await open(tester);
    duty.phoneCalendar.events = [
      ...phoneEventsOf(_december, _full),
      phoneEvent('E', DateTime(2026, 12, 8)),
    ];
    await search(tester);
    expect(findText('12월 8일 (화)'), findsOneWidget);
    expect(findText('근무가 여러 개 적혀 있어요. 어느 쪽이 맞아요?'), findsOneWidget);
    expect(button('30칸 옮기기'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^이브닝$')).last);
    await tester.pumpAndSettle();
    await tester.tap(button('31칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-12-08'), 'E');
  });

  testWidgets('takes days without a note for days off, if wanted', (
    tester,
  ) async {
    await open(tester);
    duty.phoneCalendar.events = phoneEventsOf(
      _december,
      _full.replaceAll(RegExp('[OV]'), '.'),
    );
    await search(tester);
    final days = RegExp('[OV]').allMatches(_full).length;
    expect(button('31칸 옮기기'), findsOneWidget);
    await tester.dragUntilVisible(
      findText('적지 않은 $days일은 오프로 채우기'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.tap(findText('적지 않은 $days일은 오프로 채우기'));
    await tester.pumpAndSettle();
    expect(button('${31 - days}칸 옮기기'), findsOneWidget);
  });

  testWidgets('asks whose duties are meant where there are two rosters', (
    tester,
  ) async {
    await open(tester);
    duty.phoneCalendar
      ..names = {'mine': '개인', 'theirs': '우리 집'}
      ..events = [
        ...phoneEventsOf(
          _december,
          'EEDDDOONNNOODDDOOEEEOONNNOODDDO',
          calendar: 'theirs',
        ),
        ...phoneEventsOf(_december, _full),
      ];
    await search(tester);
    expect(findText('어느 쪽이 내 근무예요?'), findsWidgets);
    expect(
      tester.widget<AppNormalButton>(button('하나를 골라주세요')).enabled,
      isFalse,
    );
    expect(
      find.bySemanticsLabel(RegExp('^개인, 이번 주, 일 오프, 월 오프, 화 데이, 수 데이')),
      findsOneWidget,
    );
    await tester.tap(find.text('개인'));
    await tester.pumpAndSettle();
    await tester.tap(button('이 근무로 계속하기'));
    await tester.pumpAndSettle();
    expect(button('31칸 옮기기'), findsOneWidget);
    expect(cell('12월 1일 \\(화\\), 데이'), findsOneWidget);

    // Back to the choice.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('우리 집'));
    await tester.pumpAndSettle();
    await tester.tap(button('이 근무로 계속하기'));
    await tester.pumpAndSettle();
    expect(cell('12월 1일 \\(화\\), 이브닝'), findsOneWidget);
  });

  testWidgets('keeps a day in sight that is looked at', (tester) async {
    await open(tester, size: const Size(390, 700));
    duty.phoneCalendar.events = phoneEventsOf(_december, _full);
    await search(tester);
    // It is in the last week, where the card about it opens.
    final day = cell('12월 30일');
    final before = tester.getRect(day);
    await tester.tap(day);
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byType(ImportDayCard));
    expect(before.bottom, greaterThan(card.top));
    expect(tester.getRect(day).bottom, lessThanOrEqualTo(card.top));
  });

  testWidgets('keeps what differs from the roster apart', (tester) async {
    await open(tester, ids: _full.replaceFirst('DD', 'EE').split('').join(' '));
    duty.phoneCalendar.events = phoneEventsOf(_december, _full);
    await search(tester);
    expect(find.text('지금 근무표와 2일 달라요'), findsOneWidget);
    expect(find.text('캘린더대로 바꾸기'), findsOneWidget);
    expect(button('2칸 옮기기'), findsOneWidget);
  });

  testWidgets('leaves what was found behind, to go on with', (tester) async {
    await open(tester);
    duty.phoneCalendar.events = phoneEventsOf(_december, _full);
    await search(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('찾아 둔 근무가 있어요'), findsOneWidget);
    await tester.tap(find.text('찾아 둔 근무가 있어요'));
    await tester.pumpAndSettle();
    expect(button('31칸 옮기기'), findsOneWidget);
    expect(visit.left!.import.source, ImportSource.phone);
  });

  for (final (name, size, scale, isDark) in [
    ('a small phone', const Size(320, 568), 1.0, false),
    ('the largest text', const Size(390, 844), 2.6, false),
    ('a tablet in the dark', const Size(1024, 768), 1.0, true),
  ]) {
    testWidgets('fits $name', (tester) async {
      await open(tester, size: size, textScale: scale, isDark: isDark);
      duty.phoneCalendar
        ..names = {'mine': '개인', 'theirs': '우리 집 캘린더 이름이 아주 길어요'}
        ..events = [
          ...phoneEventsOf(
            _december,
            'EEDDDOONNNOODDDOOEEEOONNNOODDDO',
            calendar: 'theirs',
          ),
          ...phoneEventsOf(_december, _full, names: {'N': 'NC', 'V': '여름휴가'}),
        ];
      await search(tester);
      expect(tester.takeException(), isNull);
      await tester.dragUntilVisible(
        find.text('개인'),
        find.byType(ListView),
        const Offset(0, -150),
      );
      await tapDown(tester, find.text('개인'));
      await tester.tap(button('이 근무로 계속하기'));
      await tester.pumpAndSettle();
      expect(findText('이 제목은 어떤 근무예요?'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
