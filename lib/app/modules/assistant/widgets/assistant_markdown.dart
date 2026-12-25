/// The small Markdown the assistant writes in: paragraphs, line breaks,
/// headings, lists, quotes, code, rules, tables, and bold, italic, code,
/// strikethrough and links inside a line.
///
/// It reads text that is still arriving: a list, quote or code block that
/// has not ended yet is drawn as it is so far, and with [MarkdownParser.open]
/// a `**` that has not closed yet already makes what follows bold, so the
/// text does not show its markup for a moment and then jump.
///
/// Given [RefNames], it also puts the items the text names by their refs,
/// such as `volunteer:288`, by their names, as links to them.
library;

/// What a text calls the items it names by their refs, such as
/// `volunteer:288`.
abstract interface class RefNames {
  /// What to show in place of [ref], or null to leave it as written.
  String? nameOf(String ref);
}

/// An item's ref: a kind and a number, such as `volunteer:288`.
final _ref = RegExp(r'[a-z][a-z_]*:[0-9]+');
final _wholeRef = RegExp(r'^[a-z][a-z_]*:[0-9]+$');

/// What may be the start of a ref, up to the end of the text.
final _refSoFar = RegExp(r'[a-z][a-z_]*(?::[0-9]*)?$');

/// Characters that, just before a ref, make it part of another word or of a
/// path, and just after it, part of a longer word.
final _beforeRef = RegExp(r'[A-Za-z0-9_/]');
final _afterRef = RegExp(r'[A-Za-z0-9_]');

bool _refStartsAt(String text, int index) =>
    index == 0 || !_beforeRef.hasMatch(text[index - 1]);

bool _refEndsAt(String text, int index) =>
    index >= text.length || !_afterRef.hasMatch(text[index]);

/// Whether [href] names an item by its ref, as `job:12`, rather than a page.
bool isRefLink(String href) => _wholeRef.hasMatch(href);

/// [text] with each item it names by ref named as [MarkdownParser] shows
/// it, for where the text is used as written, as when it is copied.
String nameRefs(String text, RefNames names) =>
    text.replaceAllMapped(_ref, (match) {
      final ref = match[0]!;
      if (!_refStartsAt(text, match.start) || !_refEndsAt(text, match.end)) {
        return ref;
      }
      return names.nameOf(ref) ?? ref;
    });

/// A run of text drawn one way.
class MdRun {
  const MdRun(this.text, {this.style = 0, this.href});

  static const bold = 1;
  static const italic = 2;
  static const code = 4;
  static const strike = 8;

  final String text;

  /// [bold], [italic], [code] and [strike], combined.
  final int style;

  /// Where a link goes, as written.
  final String? href;

  bool has(int flag) => style & flag != 0;

  MdRun withText(String value) => MdRun(value, style: style, href: href);
}

sealed class MdBlock {
  const MdBlock();
}

final class MdParagraph extends MdBlock {
  const MdParagraph(this.runs);

  final List<MdRun> runs;
}

final class MdHeading extends MdBlock {
  const MdHeading(this.level, this.runs);

  final int level;
  final List<MdRun> runs;
}

final class MdList extends MdBlock {
  const MdList({
    required this.ordered,
    required this.start,
    required this.items,
  });

  final bool ordered;
  final int start;
  final List<List<MdBlock>> items;
}

final class MdQuote extends MdBlock {
  const MdQuote(this.blocks);

  final List<MdBlock> blocks;
}

final class MdCode extends MdBlock {
  const MdCode(this.text);

  final String text;
}

final class MdRule extends MdBlock {
  const MdRule();
}

enum MdAlign { start, center, end }

final class MdTable extends MdBlock {
  const MdTable({
    required this.header,
    required this.rows,
    required this.aligns,
  });

  final List<List<MdRun>> header;
  final List<List<List<MdRun>>> rows;
  final List<MdAlign> aligns;
}

/// Reads Markdown into blocks.
class MarkdownParser {
  const MarkdownParser({this.open = false, this.refs});

  /// The text is still arriving: markup that has opened and not closed yet
  /// applies to the rest, instead of showing as written.
  final bool open;

  /// The names of the items the text names by their refs. Without them, refs
  /// show as written.
  final RefNames? refs;

  static final _fence = RegExp(r'^ {0,3}(`{3,}(?=[^`]*$)|~{3,})');
  static final _heading = RegExp(r'^ {0,3}(#{1,6})(?:[ \t]+(.*?))?[ \t]*$');
  static final _closingHashes = RegExp(r'[ \t]+#+[ \t]*$');
  static final _rule = RegExp(r'^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$');
  static final _quote = RegExp(r'^ {0,3}>[ \t]?');
  static final _bullet = RegExp(r'^([ \t]*)([-*+•])[ \t]+(.*)$');
  static final _bulletEmpty = RegExp(r'^([ \t]*)([-*+•])[ \t]*$');

  /// Not a date, as `2026. 12. 24.` or `12. 24.(목)` is written: as a list,
  /// its first number would count up from line to line.
  static final _number = RegExp(
    r'^([ \t]*)(\d{1,3})'
    r'(\)|\.(?![ \t]+\d{1,2}(?:\.(?!\d)| ?\([월화수목금토일]\))))[ \t]+(.*)$',
  );
  static final _tableSeparator = RegExp(
    r'^[ \t]*\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$',
  );

  List<MdBlock> parse(String text) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    return _blocks(lines, atEnd: open);
  }

  /// The marks that open a block of code on [line], if one opens there. Code
  /// that closes on the line it opens on, as ```` ```a``` ````, is part of
  /// the text around it.
  static String? fence(String line) => _fence.firstMatch(line)?.group(1);

  static bool _restBlank(List<String> lines, int from) {
    for (var i = from; i < lines.length; i++) {
      if (lines[i].trim().isNotEmpty) return false;
    }
    return true;
  }

  /// Reads [lines] into blocks. [atEnd]: they end where the text arriving
  /// ends, so the last of them is still being written.
  List<MdBlock> _blocks(List<String> lines, {bool atEnd = false}) {
    final blocks = <MdBlock>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        i++;
        continue;
      }
      final marker = fence(line);
      if (marker != null) {
        final body = <String>[];
        i++;
        while (i < lines.length) {
          final current = lines[i];
          if (current.trimLeft().startsWith(marker)) {
            i++;
            break;
          }
          body.add(current);
          i++;
        }
        blocks.add(MdCode(body.join('\n')));
        continue;
      }
      final heading = _heading.firstMatch(line);
      if (heading != null) {
        final content = (heading.group(2) ?? '').replaceFirst(
          _closingHashes,
          '',
        );
        i++;
        blocks.add(
          MdHeading(
            heading.group(1)!.length,
            inline(content, open: atEnd && _restBlank(lines, i)),
          ),
        );
        continue;
      }
      if (_rule.hasMatch(line)) {
        blocks.add(const MdRule());
        i++;
        continue;
      }
      if (_quote.hasMatch(line)) {
        final body = <String>[];
        while (i < lines.length && lines[i].trim().isNotEmpty) {
          final current = lines[i];
          body.add(current.replaceFirst(_quote, ''));
          i++;
        }
        blocks.add(
          MdQuote(_blocks(body, atEnd: atEnd && _restBlank(lines, i))),
        );
        continue;
      }
      if (_listItem(line) != null) {
        i = _list(lines, i, blocks, atEnd: atEnd);
        continue;
      }
      if (line.contains('|') &&
          i + 1 < lines.length &&
          _tableSeparator.hasMatch(lines[i + 1]) &&
          lines[i + 1].contains('-')) {
        i = _table(lines, i, blocks, atEnd: atEnd);
        continue;
      }
      final body = <String>[];
      while (i < lines.length) {
        final current = lines[i];
        if (current.trim().isEmpty) break;
        if (body.isNotEmpty && _interrupts(current, lines, i)) break;
        body.add(current.trim());
        i++;
      }
      blocks.add(
        MdParagraph(
          inline(body.join('\n'), open: atEnd && _restBlank(lines, i)),
        ),
      );
    }
    return blocks;
  }

  /// A line that starts a block of another kind and so ends a paragraph.
  bool _interrupts(String line, List<String> lines, int index) =>
      _fence.hasMatch(line) ||
      _heading.hasMatch(line) ||
      _quote.hasMatch(line) ||
      _listItem(line) != null ||
      (_rule.hasMatch(line) && line.trim().length >= 3) ||
      (line.contains('|') &&
          index + 1 < lines.length &&
          _tableSeparator.hasMatch(lines[index + 1]) &&
          lines[index + 1].contains('-'));

  static int _indent(String text) {
    var width = 0;
    for (final unit in text.codeUnits) {
      if (unit == 0x20) {
        width++;
      } else if (unit == 0x09) {
        width += 4 - width % 4;
      } else {
        break;
      }
    }
    return width;
  }

  /// (indent, ordered, number, text, content indent) of a list item line.
  static (int, bool, int, String, int)? _listItem(String line) {
    final bullet = _bullet.firstMatch(line);
    if (bullet != null) {
      final indent = _indent(bullet.group(1)!);
      final content = line.length - bullet.group(3)!.length;
      return (indent, false, 0, bullet.group(3)!, content);
    }
    // A marker alone is a list item that is being written.
    final empty = _bulletEmpty.firstMatch(line);
    if (empty != null) {
      final indent = _indent(empty.group(1)!);
      return (indent, false, 0, '', indent + 2);
    }
    final number = _number.firstMatch(line);
    if (number != null) {
      final indent = _indent(number.group(1)!);
      final content = line.length - number.group(4)!.length;
      return (
        indent,
        true,
        int.parse(number.group(2)!),
        number.group(4)!,
        content,
      );
    }
    return null;
  }

  int _list(
    List<String> lines,
    int start,
    List<MdBlock> out, {
    required bool atEnd,
  }) {
    final first = _listItem(lines[start])!;
    final indent = first.$1;
    final ordered = first.$2;
    final items = <List<String>>[];
    var contentIndent = first.$5;
    var number = first.$3;
    var i = start;
    while (i < lines.length) {
      final line = lines[i];
      final item = _listItem(line);
      if (item != null && item.$1 <= indent + 1 && item.$1 + 1 >= indent) {
        if (item.$2 != ordered) break;
        // Numbers that skip, as of questions picked out, stay as written.
        if (ordered && item.$3 != number && item.$3 != number + 1) break;
        number = item.$3;
        items.add([item.$4]);
        contentIndent = item.$5;
        i++;
        continue;
      }
      if (line.trim().isEmpty) {
        // The list goes on past a blank line only into more of itself.
        var next = i + 1;
        while (next < lines.length && lines[next].trim().isEmpty) {
          next++;
        }
        if (next >= lines.length) {
          i = next;
          break;
        }
        final following = lines[next];
        final nextItem = _listItem(following);
        final continues =
            _indent(following) > indent &&
            (nextItem == null || nextItem.$1 > indent + 1);
        final sibling =
            nextItem != null &&
            nextItem.$1 <= indent + 1 &&
            nextItem.$1 + 1 >= indent &&
            nextItem.$2 == ordered;
        if (!continues && !sibling) {
          i = next;
          break;
        }
        items.last.add('');
        i++;
        continue;
      }
      final lineIndent = _indent(line);
      if (lineIndent > indent) {
        items.last.add(_dedent(line, contentIndent));
        i++;
        continue;
      }
      // A line written right below an item carries on its text, unless it
      // starts a block of its own.
      if (!_interrupts(line, lines, i) && items.last.last.trim().isNotEmpty) {
        items.last.add(line.trim());
        i++;
        continue;
      }
      break;
    }
    final open = atEnd && _restBlank(lines, i);
    out.add(
      MdList(
        ordered: ordered,
        start: ordered ? first.$3 : 1,
        items: [
          for (final (index, item) in items.indexed)
            _blocks(item, atEnd: open && index == items.length - 1),
        ],
      ),
    );
    return i;
  }

  static String _dedent(String line, int amount) {
    var removed = 0;
    var index = 0;
    while (index < line.length && removed < amount) {
      final unit = line.codeUnitAt(index);
      if (unit == 0x20) {
        removed++;
      } else if (unit == 0x09) {
        removed += 4 - removed % 4;
      } else {
        break;
      }
      index++;
    }
    return line.substring(index);
  }

  int _table(
    List<String> lines,
    int start,
    List<MdBlock> out, {
    required bool atEnd,
  }) {
    final header = _cells(lines[start]);
    final aligns = [
      for (final cell in _cells(lines[start + 1]))
        switch ((cell.startsWith(':'), cell.endsWith(':'))) {
          (true, true) => MdAlign.center,
          (false, true) => MdAlign.end,
          _ => MdAlign.start,
        },
    ];
    final rows = <List<List<MdRun>>>[];
    var i = start + 2;
    while (i < lines.length &&
        lines[i].trim().isNotEmpty &&
        lines[i].contains('|')) {
      final cells = _cells(lines[i]);
      i++;
      final open = atEnd && _restBlank(lines, i);
      rows.add([
        for (var column = 0; column < header.length; column++)
          inline(column < cells.length ? cells[column] : '', open: open),
      ]);
    }
    out.add(
      MdTable(
        header: [for (final cell in header) inline(cell)],
        rows: rows,
        aligns: [
          for (var column = 0; column < header.length; column++)
            column < aligns.length ? aligns[column] : MdAlign.start,
        ],
      ),
    );
    return i;
  }

  static List<String> _cells(String line) {
    var text = line.trim();
    if (text.startsWith('|')) text = text.substring(1);
    if (text.endsWith('|') && !text.endsWith(r'\|')) {
      text = text.substring(0, text.length - 1);
    }
    final cells = <String>[];
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (char == r'\' && i + 1 < text.length && text[i + 1] == '|') {
        buffer.write('|');
        i++;
      } else if (char == '|') {
        cells.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    cells.add(buffer.toString().trim());
    return cells;
  }

  // ---------- Inline ----------

  static const _escapable = r'\`*_{}[]()#+-.!|~>';

  /// A `*` that multiplies, as in `60*20` or `5mg*3회`.
  static final _times = RegExp(
    r'(?<=[0-9)][\p{L}%/]{0,4})\*(?=[0-9])|(?<=[0-9)])\*(?=\()',
    unicode: true,
  );

  /// The one way to break a line within a table's cell, and its start while
  /// it is being written.
  static final _lineBreak = RegExp(r'<br\s*/?>\n?', caseSensitive: false);
  static final _lineBreakSoFar = RegExp(
    r'<(?:b(?:r\s*/?)?)?$',
    caseSensitive: false,
  );

  /// Reads the bold, italic, code, strikethrough and links in [text]. With
  /// [open], [text] is still being written.
  List<MdRun> inline(String text, {bool open = false}) {
    final tokens = _tokenize(text, open);
    _pair(tokens, open);
    return _runs(tokens);
  }

  /// With [label], [text] is a link's label, whose refs stay as written.
  List<_Token> _tokenize(String text, bool open, {bool label = false}) {
    final refs = label ? null : this.refs;
    final tokens = <_Token>[];
    final buffer = StringBuffer();
    void flush() {
      if (buffer.isEmpty) return;
      tokens.add(_Token.text(buffer.toString()));
      buffer.clear();
    }

    var i = 0;
    while (i < text.length) {
      final char = text[i];
      if (char == r'\' &&
          i + 1 < text.length &&
          _escapable.contains(text[i + 1])) {
        buffer.write(text[i + 1]);
        i += 2;
        continue;
      }
      if (char == '`') {
        var ticks = 1;
        while (i + ticks < text.length && text[i + ticks] == '`') {
          ticks++;
        }
        final fence = '`' * ticks;
        final close = text.indexOf(fence, i + ticks);
        if (close >= 0) {
          flush();
          var body = text.substring(i + ticks, close);
          if (body.length > 1 && body.startsWith(' ') && body.endsWith(' ')) {
            body = body.substring(1, body.length - 1);
          }
          tokens.add(_Token.code(body.replaceAll('\n', ' ')));
          i = close + ticks;
          continue;
        }
        if (open) {
          flush();
          tokens.add(
            _Token.code(text.substring(i + ticks).replaceAll('\n', ' ')),
          );
          i = text.length;
          continue;
        }
        buffer.write(fence);
        i += ticks;
        continue;
      }
      if (char == '[') {
        final link = _link(text, i);
        if (link != null) {
          flush();
          tokens.add(_Token.linkOpen(link.$2));
          tokens.addAll(_tokenize(link.$1, false, label: true));
          tokens.add(_Token.linkClose());
          i = link.$3;
          continue;
        }
      }
      if (char == '<') {
        final match = _lineBreak.matchAsPrefix(text, i);
        if (match != null) {
          buffer.write('\n');
          i = match.end;
          continue;
        }
        if (open && _lineBreakSoFar.matchAsPrefix(text, i) != null) break;
      }
      if (char == '*' || char == '_' || char == '~') {
        var count = 1;
        while (i + count < text.length && text[i + count] == char) {
          count++;
        }
        if (char == '~' && count < 2) {
          buffer.write(char);
          i++;
          continue;
        }
        final before = i == 0 ? ' ' : text[i - 1];
        final after = i + count >= text.length ? ' ' : text[i + count];
        if (count == 1 && _times.matchAsPrefix(text, i) != null) {
          buffer.write(char);
          i++;
          continue;
        }
        var canOpen = !_isSpace(after);
        var canClose = !_isSpace(before);
        if (char == '_') {
          // snake_case and the like stay as written.
          canOpen = canOpen && !_isWord(before);
          canClose = canClose && !_isWord(after);
        }
        if (!canOpen && !canClose) {
          buffer.write(char * count);
          i += count;
          continue;
        }
        flush();
        var left = count;
        if (char == '~') {
          tokens.add(_Token.delimiter('~~', canOpen, canClose));
          left -= 2;
          if (left > 0) buffer.write('~' * left);
        } else {
          // `***` is bold and italic. A closer lists them the other way
          // round, so that each closes what opened last.
          final sizes = [
            for (; left > 0; left -= left >= 2 ? 2 : 1) left >= 2 ? 2 : 1,
          ];
          for (final size in canClose && !canOpen ? sizes.reversed : sizes) {
            tokens.add(_Token.delimiter(char * size, canOpen, canClose));
          }
        }
        i += count;
        continue;
      }
      if (refs != null && _isLower(char) && _refStartsAt(text, i)) {
        final match = _ref.matchAsPrefix(text, i);
        if (match != null && _refEndsAt(text, match.end)) {
          // Its last digits may be on their way: shown once it is whole.
          if (open && match.end == text.length) break;
          final ref = match[0]!;
          final name = refs.nameOf(ref);
          if (name == null) {
            buffer.write(ref);
          } else {
            flush();
            tokens
              ..add(_Token.linkOpen(ref))
              ..add(_Token.text(name))
              ..add(_Token.linkClose());
          }
          i = match.end;
          continue;
        }
        // A ref being written does not show until it is whole.
        if (open && _refSoFar.matchAsPrefix(text, i) != null) break;
      }
      buffer.write(char);
      i++;
    }
    flush();
    return tokens;
  }

  static bool _isLower(String char) {
    final unit = char.codeUnitAt(0);
    return unit >= 0x61 && unit <= 0x7A;
  }

  static bool _isSpace(String char) => char.trim().isEmpty;

  static final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static bool _isWord(String char) => _wordChar.hasMatch(char);

  /// (label, href, end) of a `[label](href)` at [start].
  static (String, String, int)? _link(String text, int start) {
    var depth = 0;
    var close = -1;
    for (var i = start; i < text.length; i++) {
      final char = text[i];
      if (char == r'\') {
        i++;
        continue;
      }
      if (char == '[') depth++;
      if (char == ']') {
        depth--;
        if (depth == 0) {
          close = i;
          break;
        }
      }
      if (char == '\n' && i > start && text[i - 1] == '\n') return null;
    }
    if (close < 0 || close + 1 >= text.length || text[close + 1] != '(') {
      return null;
    }
    final end = text.indexOf(')', close + 2);
    if (end < 0) return null;
    var href = text.substring(close + 2, end).trim();
    if (href.startsWith('<') && href.endsWith('>')) {
      href = href.substring(1, href.length - 1);
    }
    final space = href.indexOf(RegExp(r'\s'));
    if (space > 0) href = href.substring(0, space);
    return (text.substring(start + 1, close), href, end + 1);
  }

  /// Matches each closing delimiter with the nearest opening one of its
  /// kind. What stays unmatched is shown as written, except that while text
  /// is arriving an opener applies to the rest of it.
  void _pair(List<_Token> tokens, bool open) {
    final stack = <_Token>[];
    for (var i = 0; i < tokens.length; i++) {
      var token = tokens[i];
      if (token.kind != _Kind.delimiter) continue;
      if (token.canClose) {
        // Of the two marks of a `***`, the one that opened last closes first.
        final next = tokens.elementAtOrNull(i + 1);
        if (next != null &&
            next.kind == _Kind.delimiter &&
            next.text != token.text &&
            next.text == stack.lastOrNull?.text) {
          tokens[i] = next;
          tokens[i + 1] = token;
          token = next;
        }
        final at = stack.lastIndexWhere((open) => open.text == token.text);
        if (at >= 0) {
          final opener = stack[at];
          opener.matched = true;
          token.matched = true;
          token.closes = true;
          stack.removeRange(at, stack.length);
          continue;
        }
      }
      if (token.canOpen) stack.add(token);
    }
    if (open) {
      for (final token in stack) {
        token.matched = true;
      }
    }
  }

  List<MdRun> _runs(List<_Token> tokens) {
    final runs = <MdRun>[];
    var style = 0;
    final hrefs = <String>[];
    void add(String text, int extra) {
      if (text.isEmpty) return;
      final href = hrefs.isEmpty ? null : hrefs.last;
      final runStyle = style | extra;
      if (runs.isNotEmpty) {
        final last = runs.last;
        if (last.style == runStyle && last.href == href) {
          runs[runs.length - 1] = last.withText(last.text + text);
          return;
        }
      }
      runs.add(MdRun(text, style: runStyle, href: href));
    }

    for (final token in tokens) {
      switch (token.kind) {
        case _Kind.text:
          add(token.text, 0);
        case _Kind.code:
          add(token.text, MdRun.code);
        case _Kind.linkOpen:
          hrefs.add(token.text);
        case _Kind.linkClose:
          if (hrefs.isNotEmpty) hrefs.removeLast();
        case _Kind.delimiter:
          if (!token.matched) {
            add(token.text, 0);
            continue;
          }
          final flag = switch (token.text) {
            '**' || '__' => MdRun.bold,
            '~~' => MdRun.strike,
            _ => MdRun.italic,
          };
          if (token.closes) {
            style &= ~flag;
          } else {
            style |= flag;
          }
      }
    }
    return runs;
  }
}

enum _Kind { text, code, delimiter, linkOpen, linkClose }

class _Token {
  _Token.text(this.text) : kind = _Kind.text, canOpen = false, canClose = false;
  _Token.code(this.text) : kind = _Kind.code, canOpen = false, canClose = false;
  _Token.linkOpen(this.text)
    : kind = _Kind.linkOpen,
      canOpen = false,
      canClose = false;
  _Token.linkClose()
    : text = '',
      kind = _Kind.linkClose,
      canOpen = false,
      canClose = false;
  _Token.delimiter(this.text, this.canOpen, this.canClose)
    : kind = _Kind.delimiter;

  final _Kind kind;
  final String text;
  final bool canOpen;
  final bool canClose;
  bool matched = false;
  bool closes = false;
}

/// Escapes [text] so that Markdown shows it as written, for values a widget
/// computes into its Markdown.
String escapeMarkdown(String text) {
  final buffer = StringBuffer();
  for (final char in text.split('')) {
    if (MarkdownParser._escapable.contains(char)) buffer.write(r'\');
    buffer.write(char);
  }
  return buffer.toString();
}
