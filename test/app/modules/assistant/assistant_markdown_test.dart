import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/flowing_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Names for the refs these tests use.
class _Names implements RefNames {
  const _Names(this.names);

  final Map<String, String> names;

  @override
  String? nameOf(String ref) => names[ref];
}

const _refs = _Names({'volunteer:288': '심폐소생술 교육', 'job:3': '병동 간호사'});

String _describe(List<MdRun> runs) => runs.map((run) {
  final marks = [
    if (run.has(MdRun.bold)) 'b',
    if (run.has(MdRun.italic)) 'i',
    if (run.has(MdRun.code)) 'c',
    if (run.has(MdRun.strike)) 's',
    if (run.href != null) 'a',
  ].join();
  return marks.isEmpty ? run.text : '[$marks:${run.text}]';
}).join();

void main() {
  const parser = MarkdownParser();

  List<MdRun> inline(String text, {bool open = false}) =>
      MarkdownParser(open: open).inline(text, open: open);

  group('inline', () {
    test('reads bold, italic, code, strikethrough and links', () {
      expect(_describe(inline('**굵게** 그리고 *기울임*')), '[b:굵게] 그리고 [i:기울임]');
      expect(_describe(inline('`코드` ~~취소~~')), '[c:코드] [s:취소]');
      expect(
        _describe(inline('[듀잇](https://www.dutyit.net/jobs/1) 보기')),
        '[a:듀잇] 보기',
      );
      expect(_describe(inline('***둘 다***')), '[bi:둘 다]');
      expect(_describe(inline('***둘 다***는, ***끝***.')), '[bi:둘 다]는, [bi:끝].');
      expect(_describe(inline('**굵게 *안쪽***은')), '[b:굵게 ][bi:안쪽]은');
    });

    test('leaves markup that does not close as it is written', () {
      expect(_describe(inline('3 * 4 = 12')), '3 * 4 = 12');
      expect(_describe(inline('**열기만')), '**열기만');
      expect(_describe(inline('snake_case_name')), 'snake_case_name');
      expect(_describe(inline(r'\*별표\*')), '*별표*');
    });

    test('a sum keeps its times signs', () {
      for (final sum in [
        '60*20=1200, 1200*2=2400',
        '(5+3)*2*(1+1)',
        '5mg*3회*7일',
      ]) {
        expect(_describe(inline(sum)), sum);
      }
      expect(_describe(inline('*1*번과 *3교대*(필수)')), '[i:1]번과 [i:3교대](필수)');
    });

    test('breaks a line at <br>, as within a table', () {
      expect(_describe(inline('데이<br>이브닝<BR />나이트')), '데이\n이브닝\n나이트');
      expect(_describe(inline('첫 줄<br/>\n둘째 줄')), '첫 줄\n둘째 줄');
      expect(_describe(inline('`<br>` 5 < 6 <b')), '[c:<br>] 5 < 6 <b');
      expect(_describe(inline('데이<b', open: true)), '데이');
    });

    test('while text arrives, markup that opened applies to the rest', () {
      expect(_describe(inline('앞 **굵게 쓰는', open: true)), '앞 [b:굵게 쓰는]');
      expect(_describe(inline('`코드 쓰는', open: true)), '[c:코드 쓰는]');
    });

    test('bold right before Korean text closes', () {
      expect(_describe(inline('**3교대**입니다')), '[b:3교대]입니다');
    });
  });

  group('blocks', () {
    test('reads headings, lists, quotes, code and rules', () {
      final blocks = parser.parse(
        '## 제목\n문단 첫 줄\n둘째 줄\n\n- 하나\n- 둘\n  - 안쪽\n\n1. 첫째\n2. 둘째\n\n> 인용\n\n---\n\n```\ncode\n```',
      );
      expect(blocks.map((block) => block.runtimeType.toString()).toList(), [
        'MdHeading',
        'MdParagraph',
        'MdList',
        'MdList',
        'MdQuote',
        'MdRule',
        'MdCode',
      ]);
      final paragraph = blocks[1] as MdParagraph;
      expect(_describe(paragraph.runs), '문단 첫 줄\n둘째 줄');
      final bullets = blocks[2] as MdList;
      expect(bullets.ordered, isFalse);
      expect(bullets.items, hasLength(2));
      expect(bullets.items[1].last, isA<MdList>());
      final numbers = blocks[3] as MdList;
      expect(numbers.ordered, isTrue);
      expect(numbers.start, 1);
      expect((blocks.last as MdCode).text, 'code');
    });

    test('code written on one line is part of the text', () {
      final blocks = parser.parse('```60 * 20```\n방울로 나눠요.\n\n- 하나');
      expect(
        _describe((blocks.first as MdParagraph).runs),
        '[c:60 * 20]\n방울로 나눠요.',
      );
      expect(blocks.last, isA<MdList>());
    });

    test('a numbered list keeps counting after a paragraph between items', () {
      final blocks = parser.parse('1. 하나\n\n설명\n\n2. 둘');
      expect((blocks.last as MdList).start, 2);
    });

    test('numbers that skip show as they are written', () {
      final blocks = parser.parse('2. 활력징후\n5. 투약 계산\n\n6. 감염 관리');
      expect(blocks.map((block) => (block as MdList).start), [2, 5]);
      expect((blocks.last as MdList).items, hasLength(2));
      // All ones still count up.
      final ones = parser.parse('1. 하나\n1. 둘\n1. 셋').single as MdList;
      expect(ones.items, hasLength(3));
    });

    test('a date at the start of a line is no list', () {
      const dates = [
        '2026. 12. 24.(목) 접수\n2026. 12. 31.(목) 마감',
        '12. 24.(목) 접수\n12. 31.(목) 마감',
        '12. 24(목) 접수\n12. 31 (목) 마감',
      ];
      for (final text in dates) {
        final block = parser.parse(text).single as MdParagraph;
        expect(_describe(block.runs), text);
      }
      final bullets = parser.parse('- 2026. 12. 24. 접수').single as MdList;
      expect(
        _describe((bullets.items.single.single as MdParagraph).runs),
        '2026. 12. 24. 접수',
      );
      // What starts with another number is still a list.
      final numbers = parser.parse('1. 3.5mL 투여\n2. 24시간 관찰').single;
      expect((numbers as MdList).items, hasLength(2));
    });

    test('reads a table', () {
      final blocks = parser.parse(
        '| 병원 | 연봉 |\n|---|---:|\n| A | 4,800 |\n| B | 4,500 |',
      );
      final table = blocks.single as MdTable;
      expect(table.header, hasLength(2));
      expect(table.rows, hasLength(2));
      expect(table.aligns, [MdAlign.start, MdAlign.end]);
      expect(_describe(table.rows[1][1]), '4,500');
    });

    test('only the text still arriving is read open', () {
      final blocks = const MarkdownParser(open: true)
          .parse('5*3 은 15\n\n**쓰는 중');
      expect(_describe((blocks.first as MdParagraph).runs), '5*3 은 15');
      expect(_describe((blocks.last as MdParagraph).runs), '[b:쓰는 중]');
    });

    test('a marker alone is a list item being written', () {
      final blocks = const MarkdownParser(open: true).parse('목록:\n-');
      expect(blocks.last, isA<MdList>());
    });
  });

  test('chunks split at blank lines outside code', () {
    expect(markdownChunks('가\n\n나\n```\n\n```\n\n다'), [
      '가',
      '나\n```\n\n```',
      '다',
    ]);
    // Code written on one line opens no block.
    expect(markdownChunks('```가```\n\n나\n\n```\n다\n\n라\n```'), [
      '```가```',
      '나',
      '```\n다\n\n라\n```',
    ]);
  });

  test('escapes computed values', () {
    expect(_describe(inline(escapeMarkdown('**값** [x](y)'))), '**값** [x](y)');
  });

  group('refs', () {
    List<MdRun> named(String text, {bool open = false}) =>
        MarkdownParser(open: open, refs: _refs).inline(text, open: open);

    test('an item named by its ref shows by its name, as a link to it', () {
      final runs = named('**volunteer:288** — 기간이 길어요');
      expect(_describe(runs), '[ba:심폐소생술 교육] — 기간이 길어요');
      expect(runs.first.href, 'volunteer:288');
      expect(_describe(named('job:3는 내일 마감이에요')), '[a:병동 간호사]는 내일 마감이에요');
      expect(
        _describe(named('(job:3, volunteer:288)')),
        '([a:병동 간호사], [a:심폐소생술 교육])',
      );
    });

    test('a ref the names do not know, or with no names, stays as written', () {
      expect(_describe(named('course:12 와 job:4')), 'course:12 와 job:4');
      expect(_describe(inline('volunteer:288')), 'volunteer:288');
    });

    test('stays as written inside a word, a path, code or a link\'s label', () {
      expect(_describe(named('subjob:3 job:3x')), 'subjob:3 job:3x');
      expect(_describe(named('dutyit.net/job:3')), 'dutyit.net/job:3');
      expect(_describe(named('`job:3`')), '[c:job:3]');
      expect(
        _describe(named('[job:3](https://dutyit.net/jobs/3)')),
        '[a:job:3]',
      );
    });

    test('a ref still being written shows once it is whole', () {
      expect(_describe(named('추천: **volunteer:28', open: true)), '추천: ');
      expect(_describe(named('추천: volun', open: true)), '추천: ');
      expect(_describe(named('추천: volunteer:', open: true)), '추천: ');
      expect(
        _describe(named('추천: volunteer:288 좋아요', open: true)),
        '추천: [a:심폐소생술 교육] 좋아요',
      );
      // Whole at the end of text that is done.
      expect(_describe(named('추천: volunteer:288')), '추천: [a:심폐소생술 교육]');
    });

    test('names them in text used as written, as it shows them', () {
      expect(
        nameRefs('**volunteer:288** 와 job:3, subjob:3, course:1', _refs),
        '**심폐소생술 교육** 와 병동 간호사, subjob:3, course:1',
      );
    });

    test('tells a link to an item from a link to a page', () {
      expect(isRefLink('job:12'), isTrue);
      expect(isRefLink('volunteer:288'), isTrue);
      expect(isRefLink('https://dutyit.net/jobs/12'), isFalse);
      expect(isRefLink('job:'), isFalse);
      expect(isRefLink('Job:12'), isFalse);
    });
  });

  test('trusts only the service\'s own pages', () {
    expect(isTrustedLink('https://www.dutyit.net/events/1'), isTrue);
    expect(isTrustedLink('https://dutyit.net'), isTrue);
    expect(isTrustedLink('http://www.dutyit.net'), isFalse);
    expect(isTrustedLink('https://dutyit.net.evil.com'), isFalse);
    expect(isTrustedLink('javascript:alert(1)'), isFalse);
  });
}
