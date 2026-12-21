import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/flowing_text.dart';
import 'package:flutter_test/flutter_test.dart';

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
    });

    test('leaves markup that does not close as it is written', () {
      expect(_describe(inline('3 * 4 = 12')), '3 * 4 = 12');
      expect(_describe(inline('**열기만')), '**열기만');
      expect(_describe(inline('snake_case_name')), 'snake_case_name');
      expect(_describe(inline(r'\*별표\*')), '*별표*');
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

    test('a numbered list keeps counting after a paragraph between items', () {
      final blocks = parser.parse('1. 하나\n\n설명\n\n2. 둘');
      expect((blocks.last as MdList).start, 2);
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
  });

  test('escapes computed values', () {
    expect(_describe(inline(escapeMarkdown('**값** [x](y)'))), '**값** [x](y)');
  });

  test('trusts only the service\'s own pages', () {
    expect(isTrustedLink('https://www.dutyit.net/events/1'), isTrue);
    expect(isTrustedLink('https://dutyit.net'), isTrue);
    expect(isTrustedLink('http://www.dutyit.net'), isFalse);
    expect(isTrustedLink('https://dutyit.net.evil.com'), isFalse);
    expect(isTrustedLink('javascript:alert(1)'), isFalse);
  });
}
