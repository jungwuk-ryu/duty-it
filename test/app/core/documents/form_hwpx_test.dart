import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:duty_it/app/core/documents/form_file.dart';
import 'package:duty_it/app/core/documents/form_hwpx.dart';
import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const paper = FormPaper(
    title: '성인간호학 <1> 실습 & 일지',
    owner: '2023123456 · 김가나',
    tables: [
      [
        (label: '날짜', text: '2026년 11월 25일 (수)', lines: 1),
        (label: '오늘 한 일', text: '활력징후를 쟀다.\n"≥ 95 %" 🙂 危險\u0007', lines: 4),
      ],
      [
        (label: '날짜', text: '2026년 11월 26일 (목)', lines: 1),
        (label: '오늘 한 일', text: '', lines: 4),
      ],
    ],
  );

  Archive open(FormPaper paper) =>
      ZipDecoder().decodeBytes(FormHwpx.of(paper), verify: true);

  String partOf(Archive archive, String name) =>
      utf8.decode(archive.findFile(name)!.content);

  /// Fails where something is opened that is not closed again.
  void expectWhole(String xml) {
    final open = <String>[];
    for (final match in RegExp(
      r'<(\?|/)?([\w:]+)[^<>]*?(/)?>',
    ).allMatches(xml)) {
      if (match[1] == '?' || match[3] != null) continue;
      if (match[1] == '/') {
        expect(open.removeLast(), match[2]);
      } else {
        open.add(match[2]!);
      }
    }
    expect(open, isEmpty);
    // What is left over are letters and what stands for some of them.
    final text = xml.replaceAll(RegExp(r'<[^<>]*>'), '');
    expect(text, isNot(contains(RegExp('[<>\u0000-\u001F]'))));
    expect(
      text.replaceAll(RegExp('&(amp|lt|gt|quot|apos);'), ''),
      isNot(contains('&')),
    );
  }

  test('is an archive that says what it is before anything else', () {
    final file = FormHwpx.of(paper);
    // The first file in it begins after 30 bytes and its name, and is stored
    // as it is.
    expect(latin1.decode(file.sublist(30, 57)), 'mimetypeapplication/hwp+zip');
    final archive = open(paper);
    expect(archive.map((each) => each.name), [
      'mimetype',
      'version.xml',
      'Contents/header.xml',
      'Contents/section0.xml',
      'Preview/PrvText.txt',
      'settings.xml',
      'META-INF/container.xml',
      'Contents/content.hpf',
      'META-INF/manifest.xml',
    ]);
  });

  test('says nothing of when it was made', () {
    for (final each in open(paper)) {
      expect(each.lastModDateTime.year, 2000, reason: each.name);
    }
    // The same words make the same file.
    expect(FormHwpx.of(paper), FormHwpx.of(paper));
  });

  test('is made of whole XML, whatever is written into it', () {
    final archive = open(paper);
    for (final each in archive) {
      if (each.name.endsWith('.xml') || each.name.endsWith('.hpf')) {
        expectWhole(partOf(archive, each.name));
      }
    }
  });

  test('holds what was written, in the order of the form', () {
    final section = partOf(open(paper), 'Contents/section0.xml');
    final texts = [
      for (final match in RegExp('<hp:t>([^<]*)</hp:t>').allMatches(section))
        match[1]!,
    ];
    expect(texts, [
      '성인간호학 &lt;1&gt; 실습 &amp; 일지',
      '2023123456 · 김가나',
      '날짜',
      '2026년 11월 25일 (수)',
      '오늘 한 일',
      '활력징후를 쟀다.',
      '"≥ 95 %" 🙂 危險',
      '날짜',
      '2026년 11월 26일 (목)',
      '오늘 한 일',
    ]);
    expect('<hp:tbl '.allMatches(section), hasLength(2));
    // One without words is there to be written into.
    expect('<hp:tc '.allMatches(section), hasLength(8));
  });

  test('names nobody where nobody is named', () {
    final section = partOf(
      open(const FormPaper(title: '실습 일지', owner: '', tables: [])),
      'Contents/section0.xml',
    );
    expect('<hp:p '.allMatches(section), hasLength(1));
  });

  test('refers only to looks that there are', () {
    final archive = open(paper);
    final header = partOf(archive, 'Contents/header.xml');
    final all = header + partOf(archive, 'Contents/section0.xml');
    for (final (reference, list) in const [
      ('borderFillIDRef', 'borderFill'),
      ('charPrIDRef', 'charPr'),
      ('paraPrIDRef', 'paraPr'),
      ('tabPrIDRef', 'tabPr'),
      ('styleIDRef', 'style'),
      ('outlineShapeIDRef', 'numbering'),
    ]) {
      final there = {
        for (final match in RegExp('<hh:$list id="(\\d+)"').allMatches(header))
          match[1]!,
        // Stands for none.
        '4294967295',
      };
      final wanted = {
        for (final match in RegExp('$reference="(\\d+)"').allMatches(all))
          match[1]!,
      };
      expect(wanted, isNotEmpty, reason: reference);
      expect(there, containsAll(wanted), reason: reference);
    }
    // Each list says how long it is.
    for (final match in RegExp(
      r'<hh:(\w+) itemCnt="(\d+)">(.*?)</hh:\1>',
    ).allMatches(header)) {
      final item = RegExp(r'<hh:(\w+)').firstMatch(match[3]!)![1]!;
      expect(
        RegExp('<hh:$item[ >]').allMatches(match[3]!),
        hasLength(int.parse(match[2]!)),
        reason: match[1],
      );
    }
  });

  test('gives a cell the room that was asked for', () {
    final section = partOf(open(paper), 'Contents/section0.xml');
    final heights = [
      for (final match in RegExp(
        r'<hp:cellSz width="\d+" height="(\d+)"/>',
      ).allMatches(section))
        int.parse(match[1]!),
    ];
    // Both cells of a row are of one height, and four lines higher than one.
    for (var i = 0; i < heights.length; i += 2) {
      expect(heights[i], heights[i + 1]);
    }
    expect(heights[2] - heights[0], 3 * 1600);
  });

  test('is written in both kinds out of what the app has with it', () async {
    final hangul = await FormFile.hangul.write(paper);
    expect(hangul, FormHwpx.of(paper));
    final pdf = PdfText(await FormFile.pdf.write(paper));
    expect(pdf.title, paper.title);
    expect(pdf.textOf(0), contains('2026년 11월 26일 (목)'));
  });
}
