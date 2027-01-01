// Whole photos are drawn and read, which takes a slow machine a while.
@Timeout.factor(4)
library;

import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/duty/views/duty_import_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_compare.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_readings.dart';
import '../../../helpers/drawn_calendar.dart';
import '../../../helpers/drawn_roster.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/shown_text.dart';

final _january = DateTime.utc(2027);

/// Bringing in one row of a ward's roster from a photo of it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  final rows = ward(31);

  /// Rosters as the app itself reads them off a drawn photo: one that says
  /// which month it is, and one that does not and has letters of its own.
  late final WardTable titled;
  late final WardTable untitled;
  late final WardTable alone;

  /// A photo that ends before the month does on either side.
  late final WardTable cut;

  setUpAll(() async {
    await DrawnCalendar.loadFont();
    final service = CaptureService(fonts: [FontFamily.pretendard]);
    Future<WardTable> read(DrawnRoster roster) async =>
        (await service.readTable(
          await roster.toPng(),
          meanings: CaptureMeaning.usual,
          now: DateTime.utc(2026, 12, 28),
        ))!;
    titled = await read(
      DrawnRoster(2027, 1, rows, title: '2027년 1월 근무표', struck: {(4, 9)}),
    );
    untitled = await read(
      DrawnRoster(2027, 1, rows, words: {...DrawnCalendar.letters, 'V': 'P1'}),
    );
    alone = await read(
      DrawnRoster(2027, 1, [
        rows.first,
        for (var row = 1; row < 12; row++) '.' * 31,
      ], title: '2027년 1월 근무표'),
    );
    cut = await read(
      DrawnRoster(
        2027,
        1,
        rows,
        look: RosterLook.capture,
        seen: (from: 7, to: 22),
      ),
    );
  });

  late DutySpaceFixture duty;
  late FakeCaptures captures;
  late FakePicker picker;
  late ImportVisit visit;

  Future<DutyImportController> open(
    WidgetTester tester, {
    List<WardTable?> tables = const [],
    List<CaptureReading?> readings = const [null],
    ImportSource source = ImportSource.photo,
    bool hasCamera = false,
    bool isRefused = false,
    List<int> picks = const [1, 1],
    String ids = '',
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
  }) async {
    duty = await DutySpaceFixture.open(ids: ids);
    visit = ImportVisit(source: source);
    picker = FakePicker(picks, hasCamera, isRefused);
    captures = FakeCaptures(readings, tables: tables);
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
        picker: picker,
        captures: captures,
        memory: FakeSignMemory(),
      ),
    );
    Get.to<void>(() => const DutyImportView());
    await tester.pumpAndSettle();
    return controller;
  }

  Finder button(String text) => find.widgetWithText(AppNormalButton, text);
  Finder row(int number) => find.bySemanticsLabel(RegExp('^$number번째 줄'));
  Finder cell(String spoken) => find.bySemanticsLabel(RegExp('^$spoken'));
  Finder choice(String label) => find.bySemanticsLabel(RegExp('^$label\$'));

  /// Taps the row by its name: most of its days are beyond the edge.
  Future<void> choose(WidgetTester tester, int number) async {
    await tester.ensureVisible(row(number));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getRect(row(number)).centerLeft + const Offset(24, 0),
    );
    await tester.pumpAndSettle();
  }

  /// Taps the button called [name] and waits until the photo is read.
  Future<void> read(WidgetTester tester, [String name = '사진 고르기']) async {
    await tester.tap(find.text(name));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
  }

  Future<void> goBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// What was read from the chosen row, which has opened to show it. Empty
  /// before one is chosen.
  String opened(WidgetTester tester) => tester
      .widgetList<DutyTile>(find.byType(DutyTile))
      .map((tile) => tile.type?.id ?? '.')
      .join();

  testWidgets('brings in the row somebody points at', (tester) async {
    await open(tester, tables: [titled]);
    expect(find.text('사진 찍기'), findsNothing);
    expect(findText('이름은 읽지 않아요. 직접 눌러 알려주세요'), findsOneWidget);

    await tester.tap(find.text('사진 고르기'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(picker.most, 1);
    expect(find.text('근무표 읽는 중'), findsOneWidget);
    expect(find.text('표의 칸과 날짜를 맞추고 있어요'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    // Nobody's row is taken for granted.
    expect(find.text('내 줄 고르기'), findsOneWidget);
    expect(picker.forgot, isTrue);
    expect(
      tester.widget<AppNormalButton>(find.byType(AppNormalButton)).enabled,
      isFalse,
    );
    expect(opened(tester), isEmpty);
    expect(visit.left, isNull);

    await choose(tester, 3);
    expect(opened(tester), rows[2]);
    await choose(tester, 2);
    expect(opened(tester), rows[1]);
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();

    expect(find.text('2027년 1월'), findsOneWidget);
    expect(duty.dutyOn('2027-01-01'), isNull);
    await tester.tap(button('31칸 옮기기'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(
      [
        for (var day = 1; day <= 31; day++)
          duty.dutyOn('2027-01-${'$day'.padLeft(2, '0')}'),
      ].join(),
      rows[1],
    );
    expect(visit.result!.month, _january);
    expect(visit.left, isNull);
  });

  testWidgets('says which row it is and what is on it', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, tables: [titled]);
    await read(tester);
    expect(
      row(1),
      findsOneWidget,
      reason: 'the days are what tells the rows apart',
    );
    expect(
      find.bySemanticsLabel('1번째 줄, 1일 데이, 2일 데이, 3일 이브닝, 4일 이브닝, 5일 나이트'),
      findsOneWidget,
    );
    await choose(tester, 1);
    expect(
      tester.getSemantics(row(1)),
      isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
    );
    expect(tester.getSemantics(row(2)), isSemantics(isChecked: false));
    handle.dispose();
  });

  testWidgets('has a look at the days somebody wrote over', (tester) async {
    await open(tester, tables: [titled]);
    await read(tester);
    await choose(tester, 5);
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();
    expect(findText('1월 9일 (토)'), findsOneWidget);
    expect(button('30칸 옮기기'), findsOneWidget);
    // Each day has what is on the photo over what was read from it.
    expect(find.byType(CapturePiece), findsAtLeast(31));
    await tester.tap(find.text('달력 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(ImportCompare), findsNothing);
    expect(find.byType(DutyMonthGrid), findsOneWidget);
    await tester.tap(find.text('사진과 비교하기'));
    await tester.pumpAndSettle();
    expect(find.byType(ImportCompare), findsOneWidget);
  });

  testWidgets('leads back to the rows, and keeps what was put right', (
    tester,
  ) async {
    await open(tester, tables: [titled]);
    await read(tester);
    await choose(tester, 2);
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();
    await tester.tap(cell('1월 4일 \\(월\\)'));
    await tester.pumpAndSettle();
    await tester.tap(choice('이브닝').last);
    await tester.pumpAndSettle();
    expect(cell('1월 4일 \\(월\\), 이브닝'), findsOneWidget);

    // The same row again is where it was.
    await goBack(tester);
    expect(opened(tester), rows[1]);
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();
    expect(cell('1월 4일 \\(월\\), 이브닝'), findsOneWidget);

    // Another one starts afresh.
    await goBack(tester);
    await choose(tester, 1);
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();
    await tester.tap(button('31칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2027-01-04'), rows.first[3]);
  });

  testWidgets('asks for the month and the letters it does not know', (
    tester,
  ) async {
    await open(tester, tables: [untitled]);
    await read(tester);
    // The one with the leave on its first days.
    final asked = rows.indexWhere((duties) => duties.startsWith('V')) + 1;
    expect(asked, isPositive, reason: 'nobody begins with it');
    await choose(tester, asked);
    expect(find.text('?'), findsWidgets);
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();
    expect(findTextContaining('이 표시는 어떤 근무예요?'), findsWidgets);
    await tapDown(tester, choice('오프'));
    await tester.tap(button('달력으로 확인하기'));
    await tester.pumpAndSettle();
    expect(findText('사진에서 몇 월인지 못 읽었어요. 맞는 달을 골라주세요'), findsOneWidget);
    await tester.tap(choice('2027년 1월'));
    await tester.pumpAndSettle();
    await tester.tap(button('31칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2027-01-01'), 'O');
  });

  testWidgets('leaves the days alone that the photo does not show', (
    tester,
  ) async {
    await open(tester, tables: [cut]);
    duty.store.setDuties({DateTime.utc(2027, 1, 3): 'N'});
    await read(tester);
    expect(row(2), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^2번째 줄, 7일 ')), findsOneWidget);
    await choose(tester, 2);
    expect(opened(tester), rows[1].substring(6, 21));
    await tester.tap(button('이 줄로 계속하기'));
    await tester.pumpAndSettle();
    await tapDown(tester, choice('2027년 1월'));
    expect(
      findText('사진에 안 나온 1–6, 22–31일은 그대로 둬요. 칸을 눌러 채워도 돼요.'),
      findsOneWidget,
    );
    expect(cell('1월 22일 \\(금\\), 사진에 안 나온 날'), findsOneWidget);

    // Whoever knows better fills one in.
    await tapDown(tester, cell('1월 22일 \\(금\\)'));
    expect(findText('사진에 안 나온 날이에요'), findsOneWidget);
    await tester.tap(choice('이브닝').last);
    await tester.pumpAndSettle();
    await tester.tap(button('16칸 옮기기'));
    await tester.pumpAndSettle();
    expect(
      [
        for (var day = 1; day <= 31; day++)
          duty.dutyOn('2027-01-${'$day'.padLeft(2, '0')}') ?? '.',
      ].join(),
      '..N...${rows[1].substring(6, 21)}E.........',
    );
  });

  testWidgets('does not ask whose row it is where there is one', (
    tester,
  ) async {
    await open(tester, tables: [alone]);
    await read(tester);
    expect(find.text('내 줄 고르기'), findsNothing);
    expect(button('31칸 옮기기'), findsOneWidget);
    await goBack(tester);
    expect(button('사진 고르기'), findsOneWidget);
    expect(find.text('읽어 둔 근무표가 있어요'), findsOneWidget);
  });

  testWidgets('says why a photo led nowhere', (tester) async {
    await open(tester, tables: [null]);
    await read(tester);
    expect(findTextContaining('이 사진에선 근무표를 못 찾았어요'), findsOneWidget);
    expect(button('사진 고르기'), findsOneWidget);
    expect(captures.opened.single.debugDisposed, isTrue);
    expect(visit.left, isNull);
  });

  testWidgets('takes a photo where the phone can', (tester) async {
    await open(tester, tables: [titled], hasCamera: true);
    expect(button('사진 고르기'), findsOneWidget);
    await read(tester, '사진 찍기');
    expect(picker.taken, 1);
    expect(find.text('내 줄 고르기'), findsOneWidget);
  });

  testWidgets('says so where the camera is not for the app', (tester) async {
    await open(tester, tables: [titled], hasCamera: true, isRefused: true);
    await read(tester, '사진 찍기');
    expect(findTextContaining('카메라를 쓸 수 없게 되어 있어요'), findsOneWidget);
    await read(tester);
    expect(find.text('내 줄 고르기'), findsOneWidget);
  });

  testWidgets('lets go of a photo nobody waits for any more', (tester) async {
    await open(tester, tables: [titled]);
    await tester.tap(find.text('사진 고르기'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('근무표 읽는 중'), findsOneWidget);
    expect(picker.forgot, isFalse);
    await goBack(tester);
    expect(picker.forgot, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(button('사진 고르기'), findsOneWidget);
  });

  testWidgets('forgets the others with the page', (tester) async {
    final controller = await open(tester, tables: [titled]);
    await read(tester);
    final image = controller.tableImage!;
    await goBack(tester);
    expect(button('사진 고르기'), findsOneWidget);
    await goBack(tester);
    expect(find.text('home'), findsOneWidget);
    await Get.delete<DutyImportController>();
    expect(visit.left, isNull);
    expect(controller.table.value, isNull);
    expect(image.debugDisposed, isTrue);
    expect(captures.opened.single.debugDisposed, isTrue);
  });

  group('does not mind the wrong way in', () {
    testWidgets('for a capture', (tester) async {
      await open(
        tester,
        tables: [null],
        readings: [readingOf(_january, rows.first)],
      );
      await read(tester);
      expect(button('31칸 옮기기'), findsOneWidget);
      expect(find.text('달력 보기'), findsOneWidget);
      expect(findTextContaining('위가 캡처'), findsOneWidget);
    });

    testWidgets('for a photo', (tester) async {
      await open(tester, tables: [titled], source: ImportSource.captures);
      await read(tester, '캡처 고르기');
      expect(find.text('내 줄 고르기'), findsOneWidget);
      await choose(tester, 2);
      await tester.tap(button('이 줄로 계속하기'));
      await tester.pumpAndSettle();
      expect(find.text('달력 보기'), findsOneWidget);
      expect(findTextContaining('위가 사진'), findsOneWidget);
    });
  });

  testWidgets('takes rosters one by one', (tester) async {
    await open(
      tester,
      tables: [null, titled],
      readings: [null, null],
      source: ImportSource.captures,
      picks: const [2, 2],
    );
    await read(tester, '캡처 고르기');
    expect(findText('병동 근무표 사진은 한 장씩 골라주세요'), findsOneWidget);

    captures.tables = const [];
    await read(tester, '캡처 고르기');
    expect(findTextContaining('고른 그림에서 달력을 못 찾았어요'), findsOneWidget);
  });

  testWidgets('leads to the other pages and back', (tester) async {
    await open(tester);
    for (final (link, there) in [
      ('캡처로 옮겨오기', '캡처 고르기'),
      ('폰 캘린더에서 찾기', '캘린더에서 찾기'),
    ]) {
      await tapDown(tester, find.text(link));
      expect(button(there), findsOneWidget);
      await goBack(tester);
      expect(button('사진 고르기'), findsOneWidget);
    }
  });

  for (final (name, size, scale, isDark) in [
    ('a small phone', const Size(320, 568), 1.0, false),
    ('the largest text', const Size(390, 844), 3.1, false),
    ('the dark', const Size(390, 844), 1.0, true),
    ('a wide screen', const Size(1180, 820), 1.0, false),
  ]) {
    testWidgets('fits $name', (tester) async {
      await open(
        tester,
        tables: [titled],
        hasCamera: true,
        size: size,
        textScale: scale,
        isDark: isDark,
      );
      expect(tester.takeException(), isNull);
      await read(tester);
      expect(tester.takeException(), isNull);
      final place = tester.getSize(row(1));
      expect(place.height, greaterThanOrEqualTo(32));
      await tester.dragUntilVisible(
        row(12),
        find.byType(ListView),
        const Offset(0, -120),
      );
      await choose(tester, 12);
      expect(tester.takeException(), isNull);
      await tester.tap(button('이 줄로 계속하기'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(button('31칸 옮기기'), findsOneWidget);
    });
  }
}
