import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:duty_it/app/core/documents/form_pdf.dart';
import 'package:duty_it/app/core/documents/true_type_font.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TrueTypeFont font(String weight) => TrueTypeFont(
    File('assets/fonts/Pretendard-$weight.ttf').readAsBytesSync(),
  );
  final plain = font('Regular');
  final bold = font('SemiBold');

  Future<PdfText> read(FormPaper paper) async =>
      PdfText(await FormPdf.of(paper, plain: plain, bold: bold));

  List<FormRow> day(String date, {String did = '', String learned = ''}) => [
    (label: '날짜', text: date, lines: 1),
    (label: '오늘 한 일', text: did, lines: 4),
    (label: '배운 것', text: learned, lines: 4),
  ];

  test('writes everything as text that can be found again', () async {
    final pdf = await read(
      FormPaper(
        title: '성인간호학 실습 일지',
        owner: '2023123456 · 김가나',
        tables: [
          day(
            '2026년 11월 25일 (수)',
            did: '활력징후를 쟀다.\nSpO₂ ≥ 95 %, 38.5 ℃ <확인> & (기록)',
          ),
        ],
      ),
    );
    expect(pdf.sheets, hasLength(1));
    expect(
      pdf.textOf(0),
      [
        '성인간호학 실습 일지',
        '2023123456 · 김가나',
        '날짜',
        '2026년 11월 25일 (수)',
        '오늘 한 일',
        '활력징후를 쟀다.',
        'SpO₂ ≥ 95 %, 38.5 ℃ <확인> & (기록)',
        '배운 것',
      ].join('\n'),
    );
    expect(pdf.title, '성인간호학 실습 일지');
    // It says neither when it was made nor where.
    expect(pdf.entries.join(), isNot(contains('Date')));
    expect(pdf.entries.join(), isNot(contains('/Producer')));
  });

  test('puts the heading in the middle and the name at the right', () async {
    final pdf = await read(
      FormPaper(title: '실습 일지', owner: '김가나', tables: [day('11월 25일')]),
    );
    final [title, owner, label, date, ..._] = pdf.sheets.single;
    expect(title.x, inInclusiveRange(230, 290));
    expect(title.size, greaterThan(owner.size));
    expect(owner.x, greaterThan(480));
    expect(label.x, lessThan(date.x));
    expect(label.y, date.y);
    expect(title.y, lessThan(owner.y));
    expect(owner.y, lessThan(label.y));
  });

  test('leaves out a name nobody gave', () async {
    final pdf = await read(
      FormPaper(title: '실습 일지', owner: '', tables: [day('11월 25일')]),
    );
    expect(pdf.sheets.single.map((line) => line.text).take(2), ['실습 일지', '날짜']);
  });

  test('breaks lines where words end', () async {
    const words = '환자의 활력징후를 재고 기록했다';
    final pdf = await read(
      FormPaper(
        title: '실습 일지',
        owner: '',
        tables: [day('', did: List.filled(6, words).join(' '))],
      ),
    );
    final lines = [
      for (final line in pdf.sheets.single)
        if (line.x > 140 && line.y > 100) line.text,
    ];
    expect(lines.length, greaterThan(1));
    expect(
      lines.join(' ').split(' '),
      List.filled(6, words).join(' ').split(' '),
    );
  });

  test('breaks a word that is longer than a line', () async {
    final word = 'a' * 300;
    final pdf = await read(
      FormPaper(
        title: '실습 일지',
        owner: '',
        tables: [day('', did: word)],
      ),
    );
    final lines = [
      for (final line in pdf.sheets.single)
        if (line.text.startsWith('aa')) line.text,
    ];
    expect(lines.length, greaterThan(2));
    expect(lines.join(), word);
  });

  test('keeps a table in one piece and numbers the sheets', () async {
    final pdf = await read(
      FormPaper(
        title: '실습 일지',
        owner: '',
        tables: [for (var i = 1; i <= 7; i++) day('11월 $i일', did: '한 일 $i')],
      ),
    );
    expect(pdf.sheets.length, greaterThan(1));
    for (final (i, sheet) in pdf.sheets.indexed) {
      final texts = [for (final line in sheet) line.text];
      // As many days as things done on them.
      expect(
        texts.where((text) => text.startsWith('11월')).length,
        texts.where((text) => text.startsWith('한 일')).length,
      );
      expect(texts.last, '${i + 1} / ${pdf.sheets.length}');
      for (final line in sheet) {
        expect(line.y, inInclusiveRange(56, 842 - 30));
      }
    }
  });

  test('goes on with a long answer on the next sheet, named again', () async {
    final pdf = await read(
      FormPaper(
        title: '실습 일지',
        owner: '',
        tables: [day('11월 1일', did: '아주 긴 하루였다. ' * 500)],
      ),
    );
    expect(pdf.sheets.length, greaterThan(1));
    final words = [
      for (final sheet in pdf.sheets)
        for (final line in sheet)
          if (line.text.contains('하루였다') || line.text.contains('아주')) line.text,
    ].join(' ');
    expect('하루였다.'.allMatches(words), hasLength(500));
    final named = pdf.sheets
        .where((sheet) => sheet.any((line) => line.text == '오늘 한 일'))
        .length;
    expect(named, greaterThan(1));
  });

  test('leaves no single line behind at the foot of a sheet', () async {
    final pdf = await read(
      const FormPaper(
        title: '실습 일지',
        owner: '',
        tables: [
          [
            (label: '오늘 한 일', text: '', lines: 37),
            (label: '배운 것', text: '하나\n둘\n셋', lines: 1),
          ],
        ],
      ),
    );
    expect(pdf.sheets, hasLength(2));
    expect(pdf.textOf(0), isNot(contains('하나')));
    expect(pdf.textOf(1), startsWith('배운 것\n하나\n둘\n셋'));
  });

  test('draws the letters that the font does not have', () async {
    final pdf = await read(
      FormPaper(
        title: '실습 일지',
        owner: '',
        tables: [day('11월 1일', did: '낙상 危險 🙂 끝')],
      ),
    );
    final texts = [for (final line in pdf.sheets.single) line.text];
    expect(texts, containsAllInOrder(['낙상 ', '危', '險', ' ', '🙂', ' 끝']));
    expect(
      pdf.entries.where((each) => each.contains('/Subtype/Image')),
      // Three letters, each with what is see-through about it.
      hasLength(6),
    );
  });

  test('takes in only the letters that are used', () async {
    final file = await FormPdf.of(
      FormPaper(title: '실습 일지', owner: '', tables: [day('11월 1일')]),
      plain: plain,
      bold: bold,
    );
    expect(file.length, lessThan(30000));
    expect(latin1.decode(file.sublist(0, 8)), '%PDF-1.7');
  });
}
