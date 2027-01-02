// Whole photos are drawn and read, which takes a slow machine a while.
@Timeout.factor(4)
library;

import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/models/upload_visit.dart';
import 'package:duty_it/app/modules/duty/views/ward_upload_view.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/roster_table.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/drawn_calendar.dart';
import '../../../helpers/drawn_roster.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/friend_space.dart' show closeFriends;
import '../../../helpers/read_names.dart';
import '../../../helpers/shown_text.dart';
import '../../../helpers/ward_space.dart';

final _january = DateTime.utc(2027);
final _names = WardSpace.rows.keys.toList();

/// Putting a roster in for the whole ward, from one photo of it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  final rows = ward(31);

  /// Rosters as the app itself reads them off a drawn photo: one that says
  /// which month it is and has two cells struck out, one that does not and has
  /// letters of its own, one whose last days are not on the photo, and one of
  /// a month long gone.
  late final WardTable titled;
  late final WardTable untitled;
  late final WardTable cut;
  late final WardTable old;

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
      DrawnRoster(
        2027,
        1,
        rows,
        title: '2027년 1월 근무표',
        struck: {(1, 5), (4, 9)},
      ),
    );
    untitled = await read(
      DrawnRoster(2027, 1, rows, words: {...DrawnCalendar.letters, 'V': 'P1'}),
    );
    cut = await read(
      DrawnRoster(2027, 1, [
        for (final duties in rows) duties.substring(0, 29),
      ], title: '2027년 1월 근무표'),
    );
    old = await read(DrawnRoster(2025, 3, rows, title: '2025년 3월 근무표'));
  });

  late WardSpace space;
  late FakeCaptures captures;
  late FakePicker picker;
  late FakeSignMemory memory;
  late UploadVisit visit;

  /// Shows the page over another one. The phone finds [found] beside the rows,
  /// or cannot read.
  Future<WardUploadController> open(
    WidgetTester tester, {
    WardTable? table,
    List<String?>? found,
    Set<String> blurred = const {},
    DateTime? asked,
    List<int> picks = const [1, 1],
    bool hasCamera = false,
    int inside = 3,
    Size size = const Size(390, 1000),
    double textScale = 1,
    bool isDark = false,
    Future<void> Function(WardSpace space)? before,
  }) async {
    space = await WardSpace.open(
      now: '2026-12-28 12:00',
      isMine: true,
      hasRoster: false,
      inside: inside,
      ids: '',
    );
    await before?.call(space);
    visit = UploadVisit(asked ?? _january);
    picker = FakePicker(picks, hasCamera);
    captures = FakeCaptures(const [null], tables: [table]);
    memory = FakeSignMemory();
    await pumpDutyPage(
      tester,
      const Text('home'),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    final controller = Get.put(
      WardUploadController(
        visit: visit,
        picker: picker,
        captures: captures,
        texts: FakeTexts(
          found == null || table == null
              ? null
              : namesBeside(table, found, blurred: blurred),
        ),
        memory: memory,
      ),
    );
    Get.to<void>(() => const WardUploadView());
    await tester.pumpAndSettle();
    space.takeTold();
    return controller;
  }

  Finder button(String text) => find.widgetWithText(AppNormalButton, text);
  Finder field(int row) => find.byType(TextField).at(row - 1);
  Finder choice(String label) => find.bySemanticsLabel(RegExp('^$label\$'));
  bool isOn(WidgetTester tester, String text) =>
      tester.widget<AppNormalButton>(button(text)).enabled;

  /// Picks a photo and waits until it is read.
  Future<void> read(WidgetTester tester) async {
    await tester.tap(find.text('사진 고르기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> goBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// Taps the cell of somebody, counted from the first row and day in sight.
  Future<void> tapCell(WidgetTester tester, int row, int day) async {
    final table = tester.getRect(find.byType(RosterTable));
    final list = tester.getRect(
      find.descendant(
        of: find.byType(RosterTable),
        matching: find.byType(ListView),
      ),
    );
    final height = (table.height - 46) / 12;
    await tester.tapAt(
      Offset(
        list.left + 34.9 * (day - .5),
        table.top + 46 + height * (row - .5),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// What the server has for somebody.
  String? dutiesOf(String name) => space.ward.rosters['2027-01']?.rows
      .where((row) => row.name == name)
      .firstOrNull
      ?.duties
      .map((id) => id ?? '.')
      .join();

  testWidgets('puts in what a photo says of everybody', (tester) async {
    final controller = await open(tester, table: titled, found: _names);
    expect(findText('근무표 한 장 찍기'), findsOneWidget);
    expect(find.text('사진 찍기'), findsNothing);
    expect(findTextContaining('이 기기 안에서만 읽어요'), findsOneWidget);

    await tester.tap(find.text('사진 고르기'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(picker.most, 1);
    expect(find.text('근무표 읽는 중'), findsOneWidget);
    expect(find.text('이름과 날짜 칸 맞추는 중'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('12줄 · 31일 읽는 중'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // Whose the rows are.
    expect(picker.forgot, isTrue);
    expect(captures.opened.single.debugDisposed, isTrue);
    expect(findText('찾은 사람 12명'), findsOneWidget);
    expect(find.bySemanticsLabel('내 줄'), findsOneWidget);
    await tap(tester, button('12명으로 계속하기'));

    // Nothing to explain, but two cells to look at.
    expect(button('1월 근무표 올리기'), findsOneWidget);
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(findText('강예린님 1월 5일 (화)'), findsOneWidget);
    await tap(tester, choice('데이'));
    expect(findText('최서진님 1월 9일 (토)'), findsOneWidget);
    await tap(tester, choice('비워 두기'));
    expect(findTextContaining('확인할 칸'), findsNothing);
    expect(space.takeTold(), isEmpty, reason: 'nothing goes before that');

    await tester.tap(button('1월 근무표 올리기'));
    await tester.pump();
    // There is no way back from here on.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(controller.step.value, UploadStep.check);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    final me = space.numberOf(WardSpace.myName);
    expect(space.takeTold(), [
      startsWith('PUT /v1/ward/rosters/2027-01?me=$me {'),
    ]);
    expect(visit.uploaded, _january);
    expect(visit.left, isNull);

    expect(space.ward.rosters['2027-01']!.rows, hasLength(12));
    expect(dutiesOf('김하린'), rows[0]);
    expect(dutiesOf('강예린'), rows[1].replaceRange(4, 5, 'D'));
    expect(dutiesOf('최서진'), rows[4].replaceRange(8, 9, '.'));
    // It is in the calendars of those who came in, and in the app at once.
    expect(space.me.duties['2027-01-01'], rows[0][0]);
    expect(space.keeper.ward!.hasRosterOf(_january), isTrue);
    expect(space.keeper.rosterNames, _names);
    await closeFriends(tester);
  });

  group('names', () {
    testWidgets('can be written where the phone reads none', (tester) async {
      await open(tester, table: titled);
      await read(tester);
      expect(findText('누구의 줄이에요?'), findsOneWidget);
      expect(isOn(tester, '이름을 적어 주세요'), isFalse);
      expect(find.byType(TextField), findsNWidgets(12));

      // Those of the ward are a tap away, and each only once.
      await tap(tester, field(1));
      expect(choice('김하린'), findsOneWidget);
      expect(choice('강예린'), findsOneWidget);
      expect(choice('박지수'), findsOneWidget);
      await tap(tester, choice('김하린'));
      expect(find.widgetWithText(TextField, '김하린'), findsOneWidget);
      // It goes on with the next row.
      expect(tester.widget<TextField>(field(2)).focusNode!.hasFocus, isTrue);
      expect(choice('김하린'), findsNothing);
      await tester.enterText(field(2), 'ㅂ');
      await tester.pumpAndSettle();
      expect(choice('강예린'), findsNothing);
      await tap(tester, choice('박지수'));
      await tester.enterText(field(3), '새로온');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field(4)).focusNode!.hasFocus, isTrue);
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      expect(findText('이름이 빈 9줄은 제외'), findsOneWidget);

      await tap(tester, button('3명으로 계속하기'));
      expect(find.byType(RosterName), findsNWidgets(3));
      await tap(tester, button('1월 근무표 올리기'));
      expect(
        [for (final row in space.ward.rosters['2027-01']!.rows) row.name],
        ['김하린', '박지수', '새로온'],
      );
      expect(dutiesOf('새로온'), rows[2]);
      await closeFriends(tester);
    });

    testWidgets('can be those of the last time', (tester) async {
      await open(
        tester,
        table: titled,
        before: (space) async =>
            space.keeper.rosterNames = [..._names.take(10), '', '신유진', '떠난이'],
      );
      await read(tester);
      expect(find.widgetWithText(TextField, '김하린'), findsNothing);
      await tap(tester, find.text('지난번 이름으로 채우기'));
      expect(find.widgetWithText(TextField, '김하린'), findsOneWidget);
      expect(tester.widget<TextField>(field(11)).controller!.text, isEmpty);
      expect(tester.widget<TextField>(field(12)).controller!.text, '신유진');
      expect(find.text('지난번 이름으로 채우기'), findsNothing);
      expect(isOn(tester, '11명으로 계속하기'), isTrue);
      // The one of that row comes first where one is missing.
      await tap(tester, field(11));
      expect(choice('떠난이'), findsOneWidget);
    });

    testWidgets('are not offered again where they were read', (tester) async {
      await open(
        tester,
        table: titled,
        found: _names,
        before: (space) async => space.keeper.rosterNames = _names,
      );
      await read(tester);
      expect(find.text('지난번 이름으로 채우기'), findsNothing);
    });

    testWidgets('must tell people apart', (tester) async {
      await open(tester, table: titled, found: [..._names.take(11), '정예린']);
      await read(tester);
      expect(isOn(tester, '같은 이름을 구분해 주세요'), isFalse);
      expect(findTextContaining('끝에 A, B를 붙여'), findsOneWidget);
      await tester.enterText(field(9), '정예린A');
      await tester.enterText(field(12), '정예린B');
      await tester.pumpAndSettle();
      expect(isOn(tester, '12명으로 계속하기'), isTrue);
    });

    testWidgets('that are hard to read are to be looked at', (tester) async {
      await open(tester, table: titled, found: _names, blurred: {'한소희'});
      await read(tester);
      expect(findTextContaining('노란 칸은 한 번 봐 주세요'), findsOneWidget);
      expect(find.bySemanticsLabel('확인 필요'), findsOneWidget);
      // Whoever goes there has seen it.
      await tap(tester, field(8));
      expect(find.bySemanticsLabel('확인 필요'), findsNothing);
      expect(findTextContaining('노란 칸은'), findsNothing);
      expect(isOn(tester, '12명으로 계속하기'), isTrue);
    });

    testWidgets('of the ward that are missing are said', (tester) async {
      await open(tester, table: titled, found: ['김하란', ..._names.skip(1)]);
      await read(tester);
      expect(findTextContaining('‘김하린’ 이름이 없어요'), findsOneWidget);
      expect(find.bySemanticsLabel('내 줄'), findsNothing);
      await tester.enterText(field(1), '김하린');
      await tester.pumpAndSettle();
      expect(findTextContaining('안 보여요'), findsNothing);
      expect(find.bySemanticsLabel('내 줄'), findsOneWidget);

      // The field somebody writes in stays the same while notes come and go.
      final editing = tester.state(find.byType(EditableText).at(1));
      await tester.enterText(field(2), '');
      await tester.enterText(field(3), '박지숙');
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(EditableText).at(1)), same(editing));
      expect(findTextContaining('강예린 · 박지수님이 안 보여요'), findsOneWidget);
    });
  });

  testWidgets('asks for the signs nobody knows, and learns them', (
    tester,
  ) async {
    await open(tester, table: untitled, found: _names);
    await read(tester);
    await tap(tester, button('12명으로 계속하기'));
    expect(findTextContaining('어떤 근무예요?'), findsWidgets);
    expect(findTextContaining('님 '), findsWidgets);
    final asked = choice('오프').evaluate().length;
    expect(isOn(tester, '$asked가지를 알려주세요'), isFalse);
    for (var i = 0; i < asked; i++) {
      await tapDown(tester, choice('오프').at(i));
    }
    await tap(tester, button('표로 확인하기'));
    // Nothing says so, but January was asked for.
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(memory.known.length, 0);
    await tap(tester, button('1월 근무표 올리기'));
    expect(dutiesOf('김하린'), rows[0].replaceAll('V', 'O'));
    expect(memory.known.length, greaterThan(0));
    expect(memory.known.toValue().map((sign) => sign['typeId']), contains('O'));
    await closeFriends(tester);
  });

  group('the month', () {
    testWidgets('is asked for where nothing tells', (tester) async {
      memory = FakeSignMemory();
      await open(
        tester,
        table: untitled,
        found: _names,
        asked: DateTime.utc(2026, 12),
      );
      await read(tester);
      await tap(tester, button('12명으로 계속하기'));
      for (var i = 0; i < choice('오프').evaluate().length; i++) {
        await tapDown(tester, choice('오프').at(i));
      }
      await tap(tester, button('표로 확인하기'));
      expect(findTextContaining('몇 월인지 못 읽었어요'), findsOneWidget);
      expect(button('몇 월인지 알려주세요'), findsOneWidget);
      await tap(tester, choice('2027년 1월'));
      expect(button('1월 근무표 올리기'), findsOneWidget);
    });

    testWidgets('is the one on the photo, whatever was asked for', (
      tester,
    ) async {
      await open(
        tester,
        table: titled,
        found: _names,
        asked: DateTime.utc(2026, 12),
      );
      await read(tester);
      await tap(tester, button('12명으로 계속하기'));
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(findText('사진은 12월이 아니라 1월 근무표예요.'), findsOneWidget);
    });

    testWidgets('says that it takes the place of another', (tester) async {
      await open(
        tester,
        table: titled,
        found: _names,
        before: (space) async {
          space.wards.upload(space.ward, space.me, '2027-01', {'김하린': 'O O'});
          await space.service.wards.refresh();
        },
      );
      await read(tester);
      await tap(tester, button('12명으로 계속하기'));
      expect(findTextContaining('지금 올라와 있는 1월 근무표를 이걸로 바꿔요'), findsOneWidget);
    });

    testWidgets('cannot be one long gone', (tester) async {
      await open(tester, table: old, found: _names);
      await read(tester);
      expect(findText('2025년 3월 근무표예요. 1년 안의 근무표만 올릴 수 있어요'), findsOneWidget);
      expect(button('사진 고르기'), findsOneWidget);
      expect(visit.left, isNull);
    });
  });

  group('a cell', () {
    testWidgets('is put right by a tap', (tester) async {
      await open(tester, table: titled, found: _names);
      await read(tester);
      await tap(tester, button('12명으로 계속하기'));
      await tapCell(tester, 1, 2);
      expect(findText('김하린님 1월 2일 (토)'), findsOneWidget);
      expect(findText('읽은 결과'), findsOneWidget);
      await tap(tester, choice('나이트'));
      expect(findText('직접 고름'), findsOneWidget);
      // Another tap puts the card away.
      await tapCell(tester, 1, 2);
      expect(findText('김하린님 1월 2일 (토)'), findsNothing);
      expect(findText('확인할 칸 2개는 비워 둠'), findsOneWidget);

      await tap(tester, button('1월 근무표 올리기'));
      expect(dutiesOf('김하린'), rows[0].replaceRange(1, 2, 'N'));
      expect(dutiesOf('강예린'), rows[1].replaceRange(4, 5, '.'));
      await closeFriends(tester);
    });

    testWidgets('that is not on the photo stays empty', (tester) async {
      await open(tester, table: cut, found: _names);
      await read(tester);
      await tap(tester, button('12명으로 계속하기'));
      expect(findTextContaining('사진에 안 나온 30–31일은 비워 둠'), findsOneWidget);
      await tap(tester, button('1월 근무표 올리기'));
      expect(dutiesOf('김하린'), '${rows[0].substring(0, 29)}..');
      await closeFriends(tester);
    });

    testWidgets('can be compared with the photo', (tester) async {
      await open(tester, table: titled, found: _names);
      await read(tester);
      await tap(tester, button('12명으로 계속하기'));
      await tap(tester, find.text('사진 보기'));
      expect(find.byType(RosterTable), findsNothing);
      expect(find.bySemanticsLabel('사진 속 근무표'), findsOneWidget);
      await tap(tester, find.text('표로 보기'));
      expect(find.byType(RosterTable), findsOneWidget);
    });
  });

  testWidgets('tells why it did not get there, and tries again', (
    tester,
  ) async {
    await open(tester, table: titled, found: _names);
    await read(tester);
    await tap(tester, button('12명으로 계속하기'));
    space.line
      ..trouble = 500
      ..troubledAt = 'PUT ';
    await tap(tester, button('1월 근무표 올리기'));
    expect(findText('올리지 못했어요. 잠시 뒤 다시 해 주세요'), findsOneWidget);
    expect(button('1월 근무표 올리기'), findsOneWidget);
    expect(space.keeper.rosterNames, isEmpty);
    expect(memory.known.length, 0);

    space.line.trouble = null;
    await tap(tester, button('1월 근무표 올리기'));
    expect(find.text('home'), findsOneWidget);
    expect(visit.uploaded, _january);
    await closeFriends(tester);
  });

  testWidgets('leads back step by step, and keeps what was read', (
    tester,
  ) async {
    final controller = await open(tester, table: titled, found: _names);
    await read(tester);
    await tester.enterText(field(3), '박지수A');
    await tester.pumpAndSettle();
    await tap(tester, button('12명으로 계속하기'));
    await tap(tester, choice('데이'));
    await goBack(tester);
    expect(find.widgetWithText(TextField, '박지수A'), findsOneWidget);
    await goBack(tester);
    expect(find.text('읽어 둔 근무표'), findsOneWidget);
    expect(findText('1월 · 12줄 · 이어서 확인'), findsOneWidget);
    await tap(tester, find.text('읽어 둔 근무표'));
    expect(find.widgetWithText(TextField, '박지수A'), findsOneWidget);
    await goBack(tester);
    await goBack(tester);
    expect(find.text('home'), findsOneWidget);

    // It can be gone on with on another visit.
    final left = visit.left!;
    await Get.delete<WardUploadController>();
    expect(left.picture.debugDisposed, isFalse);
    expect(identical(left.roster, controller.draft), isTrue);
    Get.put(
      WardUploadController(
        visit: visit = UploadVisit(_january, resumed: left),
        picker: picker,
        captures: captures,
        texts: FakeTexts(),
        memory: memory,
      ),
    );
    Get.to<void>(() => const WardUploadView());
    await tester.pumpAndSettle();
    expect(findText('찾은 사람 12명'), findsOneWidget);
    await tap(tester, button('12명으로 계속하기'));
    expect(findText('최서진님 1월 9일 (토)'), findsOneWidget);
    await tap(tester, button('1월 근무표 올리기'));
    expect(dutiesOf('박지수A'), rows[2]);
    expect(dutiesOf('강예린'), rows[1].replaceRange(4, 5, 'D'));
    await Get.delete<WardUploadController>();
    expect(left.picture.debugDisposed, isTrue);
    await closeFriends(tester);
  });

  testWidgets('says why a photo led nowhere', (tester) async {
    await open(tester);
    await read(tester);
    expect(findTextContaining('이 사진에선 근무표를 못 찾았어요'), findsOneWidget);
    expect(button('사진 고르기'), findsOneWidget);
    expect(captures.opened.single.debugDisposed, isTrue);
    expect(visit.left, isNull);
  });

  testWidgets('stays where it is without a photo', (tester) async {
    await open(tester, table: titled, picks: [0, 1]);
    await read(tester);
    expect(findText('근무표 한 장 찍기'), findsOneWidget);
    captures.readings = [];
    await read(tester);
    expect(findTextContaining('사진을 열지 못했어요'), findsOneWidget);
  });

  testWidgets('lets go of a photo nobody waits for any more', (tester) async {
    await open(tester, table: titled, found: _names);
    await tester.tap(find.text('사진 고르기'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('근무표 읽는 중'), findsOneWidget);
    await goBack(tester);
    expect(picker.forgot, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(button('사진 고르기'), findsOneWidget);
    expect(visit.left, isNull);
  });

  for (final (name, size, scale, isDark) in [
    ('a small phone', const Size(320, 568), 1.0, false),
    ('the largest text', const Size(390, 844), 3.1, false),
    ('large text on a small phone', const Size(320, 640), 2.0, true),
    ('a wide screen', const Size(1180, 820), 1.0, false),
    ('a phone on its side', const Size(844, 390), 1.0, false),
  ]) {
    testWidgets('fits $name', (tester) async {
      final controller = await open(
        tester,
        table: titled,
        found: [..._names.take(10), null, '정예린'],
        blurred: {'최서진'},
        hasCamera: true,
        size: size,
        textScale: scale,
        isDark: isDark,
      );
      expect(tester.takeException(), isNull);
      await read(tester);
      expect(tester.takeException(), isNull);
      while (find.byType(TextField).evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -100));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(field(1));
      await tester.pumpAndSettle();
      await tap(tester, field(1));
      expect(tester.takeException(), isNull);
      controller.draft!.rename(11, '');
      controller.takeNames();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // What is asked about a cell is there, whatever room there is.
      expect(findText('강예린님 1월 5일 (화)').hitTestable(), findsOneWidget);
      controller.openCell.value = null;
      controller.failure.value = '올리지 못했어요. 잠시 뒤 다시 해 주세요';
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(button('1월 근무표 올리기').hitTestable(), findsOneWidget);
    });
  }
}
