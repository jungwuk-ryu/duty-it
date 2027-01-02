import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/duty/views/duty_import_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_compare.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_signs.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_readings.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/shown_text.dart';

final _november = DateTime.utc(2026, 11);
final _october = DateTime.utc(2026, 10);

/// A whole November, which has thirty days.
const _full = 'DDEENNOODDEOONNOODDDEEOONNOODD';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  late DutySpaceFixture duty;
  late FakeCaptures captures;
  late FakeSignMemory memory;
  late ImportVisit visit;
  late FakePicker picker;

  setUp(() => memory = FakeSignMemory());

  DutyImportController controllerFor(List<CaptureReading?> readings) {
    captures = FakeCaptures(readings);
    return Get.put(
      DutyImportController(
        visit: visit,
        picker: picker,
        captures: captures,
        memory: memory,
      ),
    );
  }

  /// Opens the page over another one, to have somewhere to go back to.
  Future<DutyImportController> open(
    WidgetTester tester,
    List<CaptureReading?> readings, {
    String ids = '',
    String first = '2026-11-01',
    int? picks,
    ImportDraft? resumed,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
  }) async {
    duty = await DutySpaceFixture.open(ids: ids, first: first);
    visit = ImportVisit(resumed: resumed);
    picker = FakePicker([picks ?? readings.length, readings.length]);
    await pumpDutyPage(
      tester,
      const Text('home'),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    final controller = controllerFor(readings);
    Get.to<void>(() => const DutyImportView());
    await tester.pumpAndSettle();
    return controller;
  }

  /// Picks the pictures and waits until all of them are read.
  Future<void> read(WidgetTester tester) async {
    await tester.tap(find.text('캡처 고르기'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
  }

  Finder button(String text) => find.widgetWithText(AppNormalButton, text);
  Finder cell(String spoken) => find.bySemanticsLabel(RegExp('^$spoken'));
  Finder choice(String label) => find.bySemanticsLabel(RegExp('^$label\$'));

  testWidgets('reads a month, shows it and brings it in', (tester) async {
    await open(tester, [readingOf(_november, _full)]);
    expect(find.text('캡처를 골라요'), findsNothing);
    expect(findText('한 달이 다 보이게 캡처해요'), findsOneWidget);

    await tester.tap(find.text('캡처 고르기'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('캡처 읽는 중'), findsOneWidget);
    expect(find.text('날짜와 표시를 찾고 있어요'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('2026년 11월 · 30칸 중 30칸을 읽었어요'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    // Nothing was left to ask.
    expect(findText('이렇게 옮길게요'), findsWidgets);
    expect(picker.forgot, isTrue);
    expect(find.byType(ImportCompare), findsOneWidget);
    expect(cell('11월 1일 \\(일\\), 데이'), findsOneWidget);
    expect(cell('11월 5일 \\(목\\), 나이트'), findsOneWidget);
    expect(duty.dutyOn('2026-11-01'), isNull);

    await tester.tap(button('30칸 옮기기'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(duty.dutyOn('2026-11-01'), 'D');
    expect(duty.dutyOn('2026-11-30'), 'D');
    expect(visit.left, isNull);
    expect(visit.result!.before, hasLength(30));
    expect(visit.result!.left, 0);
    expect(visit.result!.month, _november);

    duty.store.setDuties(visit.result!.before);
    expect(duty.store.roster.value.hasMonth(_november), isFalse);
  });

  testWidgets('asks what an unknown sign stands for, once', (tester) async {
    final letters = _full.replaceAll('N', 'x').replaceAll('O', 'y');
    await open(tester, [
      readingOf(_november, letters, hinted: {'x': 'N'}),
    ]);
    await read(tester);
    expect(findText('이 표시들은 어떤 근무예요?'), findsWidgets);
    expect(find.text('10칸에 있어요'), findsOneWidget);
    expect(find.text('6칸에 있어요'), findsOneWidget);
    expect(
      tester.widget<AppNormalButton>(button('2가지를 알려주세요')).enabled,
      isFalse,
    );

    // What it looks like comes first. The most common sign is asked for first.
    Finder inCard(int card, Finder what) => find.descendant(
      of: find.byType(DutyCardFrame).at(card),
      matching: what,
    );
    Iterable<String?> namesIn(int card) => tester
        .widgetList<Text>(
          inCard(card, find.textContaining(RegExp('^(데이|이브닝|나이트|오프)\$'))),
        )
        .map((text) => text.data);
    expect(namesIn(0), ['데이', '이브닝', '나이트', '오프']);
    expect(namesIn(1), ['나이트', '데이', '이브닝', '오프']);

    await tapDown(tester, inCard(1, choice('나이트')));
    expect(find.text('나이트로 읽을게요'), findsOneWidget);
    expect(button('하나만 알려주세요'), findsOneWidget);
    await tapDown(tester, inCard(0, choice('오프')));
    expect(find.text('오프로 읽을게요'), findsOneWidget);
    await tester.tap(button('달력으로 확인하기'));
    await tester.pumpAndSettle();
    expect(cell('11월 5일 \\(목\\), 나이트'), findsOneWidget);
    await tester.tap(button('30칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-07'), 'O');

    // The next month asks nothing.
    await Get.delete<DutyImportController>();
    visit = ImportVisit();
    picker = FakePicker();
    controllerFor([readingOf(_october, '${letters}D')]);
    Get.to<void>(() => const DutyImportView());
    await tester.pumpAndSettle();
    await read(tester);
    expect(button('31칸 옮기기'), findsOneWidget);
    await tapDown(tester, find.text('6칸 · 기억하고 있었어요'));
  });

  testWidgets('says why the pictures led nowhere', (tester) async {
    await open(tester, [null], picks: 1);
    await read(tester);
    expect(findText('이 그림에선 달력을 못 찾았어요. 한 달이 다 보이는 캡처로 골라주세요'), findsOneWidget);
    // They are out of sight, and so out of memory.
    expect(captures.opened.single.debugDisposed, isTrue);
    expect(visit.left, isNull);
  });

  testWidgets('tells a picture it cannot open from one without a calendar', (
    tester,
  ) async {
    await open(tester, const [], picks: 2);
    await read(tester);
    expect(findText('그림을 열지 못했어요. 캡처나 JPG, PNG 그림으로 골라주세요'), findsOneWidget);
  });

  testWidgets('says when a calendar has nothing on it', (tester) async {
    await open(tester, [readingOf(_november, '.' * 30)]);
    await read(tester);
    expect(
      findText('달력은 찾았는데 근무 표시가 안 보여요. 근무가 적힌 화면으로 골라주세요'),
      findsOneWidget,
    );
  });

  testWidgets('goes through the days that were hard to read', (tester) async {
    final controller = await open(tester, [
      readingOf(_november, _full, unsure: {5, 12}),
    ]);
    await read(tester);
    expect(findText('11월 5일 (목)'), findsOneWidget);
    expect(findText('나이트처럼 보이는데 확실하지 않아요'), findsOneWidget);
    expect(cell('11월 5일 \\(목\\), 근무 없음, 확인 필요'), findsOneWidget);
    expect(button('28칸 옮기기'), findsOneWidget);

    // One answer leads to the next day.
    await tester.tap(choice('나이트').last);
    await tester.pumpAndSettle();
    expect(findText('11월 12일 (목)'), findsOneWidget);
    expect(button('29칸 옮기기'), findsOneWidget);
    // Which can be left alone.
    await tester.tap(cell('11월 12일 \\(목\\), 근무 없음'));
    await tester.pumpAndSettle();
    expect(controller.openDay.value, isNull);
    expect(findText('확인할 칸 1개는 그대로 둘게요. 나중에 채워도 돼요'), findsOneWidget);
    await tester.tap(button('29칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-05'), 'N');
    expect(duty.dutyOn('2026-11-12'), isNull);
    expect(visit.result!.left, 1);
  });

  testWidgets('puts any day right by hand', (tester) async {
    await open(tester, [readingOf(_november, _full)]);
    await read(tester);
    await tester.tap(cell('11월 1일 \\(일\\), 데이'));
    await tester.pumpAndSettle();
    expect(findText('이렇게 읽었어요'), findsOneWidget);
    await tester.tap(choice('이브닝').last);
    await tester.pumpAndSettle();
    expect(findText('직접 골랐어요'), findsOneWidget);
    expect(cell('11월 1일 \\(일\\), 이브닝'), findsOneWidget);
    // The rest is a tap away.
    expect(choice('연차'), findsNothing);
    await tester.tap(find.text('다른 근무'));
    await tester.pumpAndSettle();
    expect(choice('연차'), findsOneWidget);
    await tester.tap(find.text('비워 두기'));
    await tester.pumpAndSettle();
    expect(button('29칸 옮기기'), findsOneWidget);
  });

  testWidgets('asks for a month the picture does not name', (tester) async {
    await open(tester, [
      readingOf(
        _november,
        _full,
        isNamed: false,
        others: [DateTime.utc(2026, 3)],
      ),
    ]);
    await read(tester);
    expect(findText('그림에 몇 월인지 안 적혀 있어요. 맞는 달을 골라주세요'), findsOneWidget);
    // Nothing is filled as long as that is open.
    await tester.tap(button('몇 월인지 알려주세요'));
    await tester.pumpAndSettle();
    expect(duty.store.roster.value.days, isEmpty);
    await tester.tap(choice('2026년 11월'));
    await tester.pumpAndSettle();
    expect(find.text('2026년 11월'), findsOneWidget);
    expect(button('30칸 옮기기'), findsOneWidget);

    // Still to be changed.
    await tester.tap(find.text('다른 달이에요'));
    await tester.pumpAndSettle();
    await tester.tap(choice('2026년 3월'));
    await tester.pumpAndSettle();
    await tester.tap(button('30칸 옮기기'));
    await tester.pumpAndSettle();
    expect(visit.result!.month, DateTime.utc(2026, 3));
  });

  testWidgets('takes any month, however long ago it was', (tester) async {
    await open(tester, [readingOf(_november, _full)]);
    await read(tester);
    expect(find.text('2026년 11월'), findsOneWidget);
    await tester.tap(find.text('다른 달이에요'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('직접 고르기'));
    await tester.pumpAndSettle();
    expect(find.text('2026년'), findsOneWidget);
    await tester.tap(find.byTooltip('이전 해'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('이전 해'));
    await tester.pumpAndSettle();
    await tester.tap(choice('4월'));
    await tester.pumpAndSettle();
    expect(find.text('2024년 4월'), findsOneWidget);
    // It begins on another day of the week than what was read.
    expect(findTextContaining('요일이 달라요'), findsOneWidget);
    await tester.tap(button('30칸 옮기기'));
    await tester.pumpAndSettle();
    expect(visit.result!.month, DateTime.utc(2024, 4));
    expect(
      duty.store.roster.value.days.keys.every(
        (day) => day.year == 2024 && day.month == 4,
      ),
      isTrue,
    );
  });

  testWidgets('shows several months with what is left of each', (tester) async {
    await open(tester, [
      readingOf(_november, _full),
      readingOf(_october, '${_full}E', unsure: {3}),
      null,
    ]);
    await read(tester);
    // The one with a question comes first.
    expect(find.text('2026년 10월'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1칸 확인 필요\\s10월')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('확인 끝\\s11월')), findsOneWidget);
    expect(button('2달 60칸 옮기기'), findsOneWidget);
    await tester.tap(find.text('11월'));
    await tester.pumpAndSettle();
    expect(find.text('2026년 11월'), findsOneWidget);
    await tester.dragUntilVisible(
      findText('달력을 못 찾은 그림 1장은 뺐어요'),
      find.byType(ListView),
      const Offset(0, -200),
    );
  });

  testWidgets('lets the roster win where the two differ', (tester) async {
    await open(
      tester,
      [readingOf(_november, _full)],
      // The first two are days off here.
      ids: 'O O ${_full.substring(2).split('').join(' ')}',
    );
    await read(tester);
    expect(cell('11월 1일 \\(일\\), 데이.*지금은 오프'), findsOneWidget);
    expect(find.byType(DutyChangeDot), findsNWidgets(2));
    await tester.tap(find.text('달력 보기'));
    await tester.pumpAndSettle();
    expect(cell('11월 1일 \\(일\\), 데이.*지금은 오프'), findsOneWidget);
    expect(find.byType(DutyChangeDot), findsNWidgets(2));
    expect(button('2칸 옮기기'), findsOneWidget);
    await tapDown(tester, find.text('지금 그대로 두기'));
    expect(button('이미 다 들어 있어요, 닫기'), findsOneWidget);
    await tapDown(tester, find.text('캡처대로 바꾸기'));
    await tester.tap(button('2칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-02'), 'D');
    expect(visit.result!.before.values, everyElement('O'));
  });

  testWidgets('has nothing to do for a month that is the same', (tester) async {
    await open(tester, [
      readingOf(_november, _full),
    ], ids: _full.split('').join(' '));
    await read(tester);
    await tester.dragUntilVisible(
      findText('11월은 지금 근무표와 같아서 그대로 둬요'),
      find.byType(ListView),
      const Offset(0, -100),
    );
    await tester.tap(button('이미 다 들어 있어요, 닫기'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(visit.result, isNull);
    expect(visit.left, isNull);
  });

  testWidgets('fills days without a mark as days off if asked', (tester) async {
    await open(tester, [readingOf(_november, _full.replaceAll('O', '.'))]);
    await read(tester);
    // Nothing else stands for a day off, so it is on already.
    expect(button('30칸 옮기기'), findsOneWidget);
    await tapDown(tester, find.text('표시 없는 10일은 오프로 채우기'));
    expect(button('20칸 옮기기'), findsOneWidget);
    expect(find.textContaining('확인할 칸'), findsNothing);
  });

  testWidgets('a sign that was read wrong is put right for all its days', (
    tester,
  ) async {
    await open(tester, [readingOf(_november, _full)]);
    await read(tester);
    await tapDown(tester, find.text('5칸'));
    // Whoever has never used it finds it among the others.
    final row = find.bySubtype<ImportSigns>();
    await tapDown(
      tester,
      find.descendant(of: row, matching: find.text('다른 근무')),
    );
    await tapDown(tester, find.descendant(of: row, matching: choice('교육')));
    await tester.dragUntilVisible(
      cell('11월 3일 \\(화\\) 문화의 날|11월 3일 \\(화\\), 교육'),
      find.byType(ListView),
      const Offset(0, 200),
    );
    expect(cell('11월 21일 \\(토\\), 교육'), findsOneWidget);
    await tester.tap(button('30칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-22'), 'T');
    // And stays so for the next time.
    expect(memory.known.length, 4);
  });

  testWidgets('keeps what was read for whoever leaves', (tester) async {
    await open(tester, [
      readingOf(_november, _full, unsure: {5}),
    ]);
    await read(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // Back at the start, where one can go on.
    expect(find.text('읽어 둔 달력이 있어요'), findsOneWidget);
    expect(findTextContaining('11월'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    final left = visit.left!;
    expect(left.import.months.single.month, _november);
    expect(left.pictures.single.image!.debugDisposed, isFalse);

    await Get.delete<DutyImportController>();
    expect(left.pictures.single.image!.debugDisposed, isFalse);
    visit = ImportVisit(resumed: left);
    controllerFor([]);
    Get.to<void>(() => const DutyImportView());
    await tester.pumpAndSettle();
    expect(findText('11월 5일 (목)'), findsOneWidget);
  });

  testWidgets('stops reading when somebody goes back', (tester) async {
    await open(tester, [
      readingOf(_november, _full),
      readingOf(_october, '${_full}E'),
    ]);
    await tester.tap(find.text('캡처 고르기'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('2장 중 1장째예요'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('캡처 고르기'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('캡처 고르기'), findsOneWidget);
    expect(captures.opened.every((image) => image.debugDisposed), isTrue);
    expect(visit.left, isNull);
  });

  for (final (name, size, scale, isDark) in [
    ('on a small phone', const Size(320, 568), 1.0, false),
    ('with the largest text', const Size(390, 844), 3.1, false),
    ('in the dark', const Size(390, 844), 1.0, true),
    ('on a wide screen', const Size(1180, 820), 1.0, false),
  ]) {
    testWidgets('fits $name', (tester) async {
      await open(
        tester,
        [
          readingOf(
            _november,
            _full.replaceAll('N', 'x').replaceAll('O', '.'),
            unsure: {4},
          ),
          readingOf(
            DateTime.utc(2026, 8),
            '${_full}E',
            isNamed: false,
            others: [DateTime.utc(2026, 5)],
          ),
        ],
        ids: 'E E',
        size: size,
        textScale: scale,
        isDark: isDark,
      );
      expect(tester.takeException(), isNull);
      await read(tester);
      expect(tester.takeException(), isNull);
      await tester.dragUntilVisible(
        choice('나이트'),
        find.byType(ListView),
        const Offset(0, -100),
      );
      await tapDown(tester, choice('나이트'));
      await tester.tap(find.byType(AppNormalButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
