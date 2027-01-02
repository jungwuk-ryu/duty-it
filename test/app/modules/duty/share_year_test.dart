import 'package:duty_it/app/core/documents/print_page.dart';
import 'package:duty_it/app/modules/duty/widgets/records/year_map.dart';
import 'package:duty_it/app/modules/duty/widgets/share/share_year_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/share/year_picture.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/pdf_text.dart';
import '../../../helpers/sharing_phone.dart';
import '../../../helpers/shown_text.dart';

/// A whole year that goes on like this, from New Year's Day on.
final _year = [
  for (var day = 0; day < 365; day++)
    'D D E E - N N O O D L E O'.split(' ')[day % 13],
].join(' ');

/// What the phone is handed to keep, by the channel it goes over. It [answers]
/// whether it is there, or null when the person left.
List<Map<String, Object?>> _keeps(
  WidgetTester tester,
  String channel, {
  bool canSave = true,
  bool? answers = true,
}) {
  final kept = <Map<String, Object?>>[];
  final it = MethodChannel('com.dutyit.app/$channel');
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(it, (call) async {
      if (call.method == 'canSave') return canSave;
      if (call.method != 'save') return null;
      kept.add((call.arguments as Map).cast());
      return answers;
    });
  addTearDown(() => messenger.setMockMethodCallHandler(it, null));
  return kept;
}

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(390, 1000),
  double textScale = 1,
  String now = '2026-12-31 12:00',
}) async {
  final duty = await DutySpaceFixture.open(
    first: '2026-01-01',
    ids: _year,
    now: now,
  );
  duty.store.setOvertime(dutyDate('2026-03-03'), 65);
  await pumpDutyPage(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => ShareYearSheet.show(context, year: 2026),
        child: const Text('열기'),
      ),
    ),
    size: size,
    textScale: textScale,
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

/// Lets what takes real time go on until [isDone].
Future<void> _wait(WidgetTester tester, bool Function() isDone) async {
  for (var i = 0; i < 400 && !isDone(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _askForPage(WidgetTester tester) async {
  await tester.tap(find.text('PDF'));
  await _wait(tester, () => find.byType(PrintPageView).evaluate().isNotEmpty);
}

Future<void> _close(WidgetTester tester) async {
  // A snack bar that is still there.
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  closeDutySpace();
}

void main() {
  testWidgets('the year is kept as a picture among the photos', (tester) async {
    final kept = _keeps(tester, 'pictures');
    await _open(tester);
    expect(find.text('2026년 기록 보내기'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(YearPicture),
        matching: find.byType(YearMap),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('이미지 저장'));
    await _wait(tester, () => kept.isNotEmpty);
    expect(kept.single['name'], '듀잇 2026년 기록.png');
    final bytes = kept.single['picture']! as Uint8List;
    expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
    expect(ByteData.sublistView(bytes).getUint32(16), 390 * 3);
    expect(findText('사진에 저장했어요'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('overtime is told only when that is asked for', (tester) async {
    _keeps(tester, 'pictures');
    await _open(tester);
    final inPicture = find.descendant(
      of: find.byType(YearPicture),
      matching: find.text('초과 근무'),
    );
    expect(inPicture, findsNothing);
    await tester.tap(find.text('초과 근무 담기'));
    await tester.pumpAndSettle();
    expect(inPicture, findsOneWidget);
    await _close(tester);
  });

  testWidgets('the year is kept as a page that can be searched', (
    tester,
  ) async {
    final kept = _keeps(tester, 'files');
    await _open(tester);
    await _askForPage(tester);
    await tester.tap(find.text('파일로 저장'));
    await _wait(tester, () => kept.isNotEmpty);
    expect(kept.single['name'], '듀잇 2026년 기록.pdf');
    expect(kept.single['type'], 'application/pdf');
    expect(findText('파일을 저장했어요'), findsOneWidget);

    final pdf = PdfText(kept.single['content']! as Uint8List);
    expect(pdf.title, '2026년 근무 기록');
    expect(pdf.sheets, hasLength(1));
    final lines = [for (final line in pdf.sheets.single) line.text];
    expect(lines, containsAllInOrder(['1월', '2월', '12월', '합계']));
    // Of each month and of the year; the first row ends in its own numbers.
    expect(lines, contains('듀잇에 직접 적은 기록 · 2026년 12월 31일 기준'));
    expect(lines.where((line) => line == 'N').length, greaterThan(50));
    expect(pdf.textOf(0), isNot(contains('초과')));
    await _close(tester);
  });

  testWidgets('everything on the page lies within it', (tester) async {
    _keeps(tester, 'files');
    await _open(tester);
    await tester.tap(find.text('초과 근무 담기'));
    await tester.pumpAndSettle();
    await _askForPage(tester);
    final page = tester.widget<PrintPageView>(find.byType(PrintPageView)).page;
    final paper = Offset.zero & page.size;
    final fonts = (await tester.runAsync(PrintFonts.load))!;
    // The first is the paper itself.
    for (final mark in page.marks.skip(1)) {
      final box = switch (mark) {
        PrintBox(:final box) => box,
        PrintText(:final text, :final size, :final isBold) => () {
          final width = fonts.widthOf(text, size, isBold: isBold);
          return Rect.fromLTWH(
            mark.startOf(width),
            mark.at.dy - size,
            width,
            size,
          );
        }(),
      };
      expect(
        paper.deflate(28).contains(box.topLeft) &&
            paper.deflate(28).contains(box.bottomRight),
        isTrue,
        reason: '$box ${mark is PrintText ? mark.text : ''}',
      );
    }
    await _close(tester);
  });

  testWidgets('it says what is still to come', (tester) async {
    _keeps(tester, 'files');
    _keeps(tester, 'pictures');
    await _open(tester, now: '2026-08-15 12:00');
    expect(find.text('2026년 8월 15일 기준, 그 뒤는 예정된 근무'), findsOneWidget);
    await _askForPage(tester);
    final page = tester.widget<PrintPageView>(find.byType(PrintPageView)).page;
    expect(
      page.marks.whereType<PrintText>().map((mark) => mark.text),
      contains('듀잇에 직접 적은 기록 · 2026년 8월 15일 기준 · 그 뒤는 예정된 근무'),
    );
    await _close(tester);
  });

  testWidgets('who leaves without saying where to is told nothing', (
    tester,
  ) async {
    final kept = _keeps(tester, 'files', answers: null);
    await _open(tester);
    await _askForPage(tester);
    await tester.tap(find.text('파일로 저장'));
    await _wait(tester, () => kept.isNotEmpty);
    expect(findTextContaining('저장했어요'), findsNothing);
    expect(findTextContaining('못했어요'), findsNothing);
    await _close(tester);
  });

  testWidgets('the page is sent, also where it cannot be kept', (tester) async {
    _keeps(tester, 'files', canSave: false);
    final phone = SharingPhone(tester);
    await _open(tester);
    await _askForPage(tester);
    expect(find.text('파일로 저장'), findsNothing);
    await tester.tap(find.text('보내기'));
    await _wait(tester, () => phone.files.isNotEmpty);
    final sent = phone.files.single;
    expect(sent.name, '듀잇 2026년 기록.pdf');
    expect(sent.type, 'application/pdf');
    expect(PdfText(sent.content).sheets, hasLength(1));
    await _close(tester);
  });

  testWidgets('it fits large text on a small phone', (tester) async {
    await _open(tester, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    await _askForPage(tester);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });
}
