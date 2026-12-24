import 'dart:math' as math;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// How far an answer's text has been shown, kept with its turn so that the
/// text does not flow in again when it scrolls back into view.
class RevealMemo {
  int shown = 0;
}

/// How Markdown in the assistant's answers looks.
class AssistantMarkdownStyle {
  const AssistantMarkdownStyle({
    required this.body,
    required this.colors,
    this.blockGap = 10,
  });

  factory AssistantMarkdownStyle.of(BuildContext context, {double size = 15}) {
    final colors = AssistantColors.of(context);
    return AssistantMarkdownStyle(
      body: AssistantText.body(colors).copyWith(fontSize: size),
      colors: colors,
    );
  }

  final TextStyle body;
  final AssistantColors colors;
  final double blockGap;

  TextStyle heading(int level) => body.copyWith(
    fontSize: level <= 2 ? (body.fontSize ?? 15) + 2 : body.fontSize,
    fontWeight: FontWeight.w700,
    height: 1.5,
  );

  TextStyle get code => body.copyWith(
    fontFamily: 'Menlo',
    fontFamilyFallback: const ['Roboto Mono', 'monospace'],
    fontSize: (body.fontSize ?? 15) - 1.5,
    height: 1.55,
  );
}

/// Splits Markdown where a blank line ends a block, outside code, so that
/// the finished pieces of an answer are read and laid out once while the
/// rest is still arriving.
List<String> markdownChunks(String text) {
  final chunks = <String>[];
  final lines = text.split('\n');
  final buffer = <String>[];
  String? fence;
  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (fence == null) {
      fence = MarkdownParser.fence(trimmed);
    } else if (trimmed.startsWith(fence)) {
      fence = null;
    }
    if (fence == null && line.trim().isEmpty) {
      if (buffer.isNotEmpty) {
        chunks.add(buffer.join('\n'));
        buffer.clear();
      }
      continue;
    }
    buffer.add(line);
  }
  if (buffer.isNotEmpty) chunks.add(buffer.join('\n'));
  return chunks;
}

/// Links an answer may open: the service's own pages.
bool isTrustedLink(String href) {
  final uri = Uri.tryParse(href.trim());
  if (uri == null || uri.scheme != 'https') return false;
  return uri.host == 'dutyit.net' || uri.host == 'www.dutyit.net';
}

/// Lays Markdown out as widgets.
class _MarkdownRenderer {
  _MarkdownRenderer(this.style, this.onLink, this.recognizers);

  final AssistantMarkdownStyle style;
  final void Function(String href)? onLink;
  final List<GestureRecognizer> recognizers;

  /// Blocks one after another. The last block gets [trailing] after its
  /// last line, and its last [fade] characters fade in.
  Widget blocks(List<MdBlock> blocks, {InlineSpan? trailing, _Fade? fade}) {
    if (blocks.isEmpty) {
      return trailing == null
          ? const SizedBox.shrink()
          : Text.rich(TextSpan(children: [trailing]), style: style.body);
    }
    if (blocks.length == 1) {
      return block(blocks.single, trailing: trailing, fade: fade);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in blocks.indexed) ...[
          if (index > 0) SizedBox(height: style.blockGap),
          block(
            item,
            trailing: index == blocks.length - 1 ? trailing : null,
            fade: index == blocks.length - 1 ? fade : null,
          ),
        ],
      ],
    );
  }

  Widget block(MdBlock block, {InlineSpan? trailing, _Fade? fade}) {
    final colors = style.colors;
    switch (block) {
      case MdParagraph(:final runs):
        return _text(runs, style.body, trailing: trailing, fade: fade);
      case MdHeading(:final level, :final runs):
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Semantics(
            header: true,
            child: _text(
              runs,
              style.heading(level),
              trailing: trailing,
              fade: fade,
            ),
          ),
        );
      case MdList(:final ordered, :final start, :final items):
        final digits = '${start + items.length - 1}'.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, item) in items.indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ListMark(
                      ordered ? '${start + index}.' : '•',
                      width: ordered ? 12.0 + digits * 9 : 18,
                      style: style.body.copyWith(
                        color: ordered ? colors.secondary : colors.muted,
                        fontWeight: ordered ? FontWeight.w600 : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Expanded(
                      child: blocks(
                        item,
                        trailing: index == items.length - 1 ? trailing : null,
                        fade: index == items.length - 1 ? fade : null,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case MdQuote(blocks: final inner):
        return Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colors.cardBorder, width: 3),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colors.secondary),
            child: _MarkdownRenderer(
              AssistantMarkdownStyle(
                body: style.body.copyWith(color: colors.secondary),
                colors: colors,
                blockGap: style.blockGap,
              ),
              onLink,
              recognizers,
            ).blocks(inner, trailing: trailing, fade: fade),
          ),
        );
      case MdCode(:final text):
        return Container(
          decoration: BoxDecoration(
            color: colors.subtleFill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.hairline),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Text.rich(
              TextSpan(
                children: [
                  ..._fadeSpans([MdRun(text)], style.code, fade),
                  ?trailing,
                ],
              ),
              style: style.code,
            ),
          ),
        );
      case MdRule():
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Divider(height: 1, thickness: 1, color: colors.rule),
        );
      case MdTable(:final header, :final rows, :final aligns):
        return _table(header, rows, aligns, trailing: trailing, fade: fade);
    }
  }

  Widget _table(
    List<List<MdRun>> header,
    List<List<List<MdRun>>> rows,
    List<MdAlign> aligns, {
    InlineSpan? trailing,
    _Fade? fade,
  }) {
    final colors = style.colors;
    final cellStyle = style.body.copyWith(fontSize: 14, height: 1.5);
    TextAlign align(int column) => switch (aligns[column]) {
      MdAlign.start => TextAlign.start,
      MdAlign.center => TextAlign.center,
      MdAlign.end => TextAlign.end,
    };
    Widget cell(
      List<MdRun> runs,
      int column, {
      bool head = false,
      bool last = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: _text(
        runs,
        head ? cellStyle.copyWith(fontWeight: FontWeight.w700) : cellStyle,
        align: align(column),
        trailing: last ? trailing : null,
        fade: last ? fade : null,
      ),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(
            horizontalInside: BorderSide(color: colors.hairline),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(color: colors.subtleFill),
              children: [
                for (final (column, runs) in header.indexed)
                  cell(
                    runs,
                    column,
                    head: true,
                    last: rows.isEmpty && column == header.length - 1,
                  ),
              ],
            ),
            for (final (index, row) in rows.indexed)
              TableRow(
                children: [
                  for (final (column, runs) in row.indexed)
                    cell(
                      runs,
                      column,
                      last:
                          index == rows.length - 1 && column == row.length - 1,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _text(
    List<MdRun> runs,
    TextStyle base, {
    TextAlign align = TextAlign.start,
    InlineSpan? trailing,
    _Fade? fade,
  }) {
    return Text.rich(
      TextSpan(
        children: [..._keepWords(_fadeSpans(runs, base, fade)), ?trailing],
      ),
      style: base,
      textAlign: align,
    );
  }

  /// Korean words kept whole where lines wrap, as elsewhere in the app: a
  /// word's syllables are joined, also where a word runs from one span on
  /// into the next, as a bold word into its particle.
  static List<InlineSpan> _keepWords(List<InlineSpan> spans) {
    final kept = <InlineSpan>[];
    // The text so far ends inside a word.
    var within = false;
    for (final span in spans) {
      final text = span is TextSpan ? span.text : null;
      if (span is! TextSpan || text == null || text.isEmpty) {
        kept.add(span);
        within = false;
        continue;
      }
      final joined = AppUtils.keepWords(text);
      final continues = within && !_space.hasMatch(text[0]);
      kept.add(
        TextSpan(
          text: continues ? '\u2060$joined' : joined,
          style: span.style,
          recognizer: span.recognizer,
        ),
      );
      within = !_space.hasMatch(text[text.length - 1]);
    }
    return kept;
  }

  static final _space = RegExp(r'\s');

  /// The runs as spans, the last [fade] characters fading in.
  List<InlineSpan> _fadeSpans(List<MdRun> runs, TextStyle base, _Fade? fade) {
    if (fade == null || fade.count <= 0) {
      return [for (final run in runs) _span(run, base, 1)];
    }
    final spans = <InlineSpan>[];
    var remaining = runs.fold<int>(0, (sum, run) => sum + run.text.length);
    for (final run in runs) {
      final text = run.text;
      final start = remaining - text.length;
      // Characters from the end: [start, remaining).
      if (start >= fade.count) {
        spans.add(_span(run, base, 1));
        remaining = start;
        continue;
      }
      var cursor = 0;
      while (cursor < text.length) {
        final fromEnd = remaining - cursor;
        final opacity = fade.opacityAt(fromEnd - 1);
        // Characters that share an opacity step go together, and an emoji
        // is never cut in two: its halves are not text on their own.
        var next = cursor + 1;
        while (next < text.length &&
            (fade.opacityAt(remaining - next - 1) == opacity ||
                CharacterRange.at(text, next).isNotEmpty)) {
          next++;
        }
        spans.add(
          _span(run.withText(text.substring(cursor, next)), base, opacity),
        );
        cursor = next;
      }
      remaining = start;
    }
    return spans;
  }

  InlineSpan _span(MdRun run, TextStyle base, double opacity) {
    final colors = style.colors;
    var color = base.color ?? colors.text;
    final href = run.href;
    // An item the text names opens like a link to a page, without its
    // underline.
    final item = href != null && isRefLink(href);
    final linked =
        href != null && (item || isTrustedLink(href)) && onLink != null;
    if (linked) color = colors.link;
    var textStyle = TextStyle(
      fontWeight: run.has(MdRun.bold) ? FontWeight.w700 : null,
      fontStyle: run.has(MdRun.italic) ? FontStyle.italic : null,
      decoration: run.has(MdRun.strike)
          ? TextDecoration.lineThrough
          : (linked && !item ? TextDecoration.underline : null),
      decorationColor: linked ? colors.link.withValues(alpha: .4) : null,
      color: opacity < 1 ? color.withValues(alpha: color.a * opacity) : color,
    );
    if (run.has(MdRun.code)) {
      textStyle = textStyle.merge(
        style.code.copyWith(
          fontSize: (base.fontSize ?? 15) - 1.5,
          height: base.height,
          backgroundColor: colors.fill,
          color: textStyle.color,
        ),
      );
    }
    GestureRecognizer? recognizer;
    if (linked) {
      final tap = TapGestureRecognizer()..onTap = () => onLink!(href);
      recognizers.add(tap);
      recognizer = tap;
    }
    return TextSpan(text: run.text, style: textStyle, recognizer: recognizer);
  }
}

/// How the newest characters fade in: [count] characters from the end, the
/// newest the faintest, all of them [settled] of the way to full.
class _Fade {
  const _Fade(this.count, this.settled);

  final int count;
  final double settled;

  static const steps = 4;

  /// Opacity of the character [fromEnd] places before the end, from 0.
  double opacityAt(int fromEnd) {
    if (fromEnd >= count) return 1;
    final step = (fromEnd * steps ~/ count) + 1;
    final base = step / (steps + 1);
    return (base + (1 - base) * settled).clamp(0.0, 1.0);
  }
}

/// The number or dot before a list's item. Its room grows with the text, so
/// that a number stays on one line.
class _ListMark extends StatelessWidget {
  const _ListMark(this.mark, {required this.width, required this.style});

  final String mark;

  /// The room in text of the usual size.
  final double width;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize ?? 15;
    return SizedBox(
      width: width * MediaQuery.textScalerOf(context).scale(size) / size,
      child: Text(mark, style: style),
    );
  }
}

/// Markdown laid out as it is, such as an answer that already arrived or a
/// widget's text.
class AssistantMarkdown extends StatefulWidget {
  const AssistantMarkdown({
    super.key,
    required this.text,
    this.style,
    this.onLink,
    this.refs,
  });

  final String text;
  final AssistantMarkdownStyle? style;

  /// Opens a link: a page, or an item the text names by its ref.
  final void Function(String href)? onLink;

  /// The names of the items the text names by their refs.
  final RefNames? refs;

  @override
  State<AssistantMarkdown> createState() => _AssistantMarkdownState();
}

class _AssistantMarkdownState extends State<AssistantMarkdown> {
  final _recognizers = <GestureRecognizer>[];

  void _clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final style = widget.style ?? AssistantMarkdownStyle.of(context);
    final renderer = _MarkdownRenderer(style, widget.onLink, _recognizers);
    final parser = MarkdownParser(refs: widget.refs);
    final chunks = markdownChunks(widget.text);
    return renderer.blocks([
      for (final chunk in chunks) ...parser.parse(chunk),
    ]);
  }
}

/// An answer's text, flowing in as it arrives: a little behind the stream
/// and evenly, whatever size the pieces come in, the newest characters
/// fading in after a caret.
class FlowingText extends StatefulWidget {
  const FlowingText({
    super.key,
    required this.text,
    required this.memo,
    this.animate = true,
    this.writing = false,
    this.caret = false,
    this.onLink,
    this.refs,
    this.onRevealed,
  });

  final String text;

  /// How far the text was shown before, by an earlier view of it.
  final RevealMemo memo;

  /// The text flows in. Otherwise all of it shows at once.
  final bool animate;

  /// More of the text is still coming.
  final bool writing;

  /// Shows a caret after the text, while it is being written.
  final bool caret;

  /// Opens a link: a page, or an item the text names by its ref.
  final void Function(String href)? onLink;

  /// The names of the items the text names by their refs, as `job:12`.
  final RefNames? refs;

  /// More of the text showed: the view may keep up with it.
  final VoidCallback? onRevealed;

  @override
  State<FlowingText> createState() => _FlowingTextState();
}

class _FlowingTextState extends State<FlowingText>
    with SingleTickerProviderStateMixin {
  static const _fadeCount = 14;
  static const _minSpeed = 48.0;

  late final Ticker _ticker = createTicker(_tick);
  late double _shown;
  double _settled = 1;
  Duration _last = Duration.zero;
  final _recognizers = <GestureRecognizer>[];

  /// Finished chunks and how they were laid out, by their text.
  final _built = <(String, Widget)>[];
  AssistantMarkdownStyle? _builtStyle;

  @override
  void initState() {
    super.initState();
    _shown = widget.animate
        ? math.min(widget.memo.shown, widget.text.length).toDouble()
        : widget.text.length.toDouble();
    widget.memo.shown = _shown.floor();
    _settled = _shown >= widget.text.length ? 1 : 0;
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced) _showAll();
  }

  void _showAll() {
    _shown = widget.text.length.toDouble();
    _settled = 1;
    widget.memo.shown = _shown.floor();
  }

  @override
  void didUpdateWidget(FlowingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An item the text named came, as with a widget after the text.
    if (widget.refs != oldWidget.refs) _built.clear();
    final text = widget.text;
    final shown = math.min(_shown.floor(), oldWidget.text.length);
    if (!text.startsWith(oldWidget.text.substring(0, shown))) {
      // The text was replaced: flow on from what it still shares.
      _shown = _commonPrefix(oldWidget.text, text).toDouble();
    }
    if (!widget.animate || _reduced) _shown = text.length.toDouble();
    if (_shown > text.length) _shown = text.length.toDouble();
    widget.memo.shown = _shown.floor();
    _schedule();
  }

  @override
  void dispose() {
    _ticker.dispose();
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static int _commonPrefix(String a, String b) {
    final length = math.min(a.length, b.length);
    var i = 0;
    while (i < length && a.codeUnitAt(i) == b.codeUnitAt(i)) {
      i++;
    }
    return i;
  }

  void _schedule() {
    final behind = _shown < widget.text.length || _settled < 1;
    if (behind && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final seconds = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, .25);
    _last = elapsed;
    final target = widget.text.length.toDouble();
    final backlog = target - _shown;
    if (backlog > 0) {
      // Even when pieces arrive in bursts, and never far behind them.
      final speed = math.max(_minSpeed, backlog / (widget.writing ? .45 : .28));
      _shown = math.min(target, _shown + speed * seconds);
      _settled = 0;
    } else {
      _settled = math.min(1, _settled + seconds / .22);
    }
    widget.memo.shown = _shown.floor();
    if (_shown >= target && _settled >= 1) {
      _ticker.stop();
    }
    setState(() {});
    if (backlog > 0) widget.onRevealed?.call();
  }

  /// The text shown so far, not splitting a character in two, not even an
  /// emoji put together from several.
  String get _visible {
    final text = widget.text;
    final end = _shown.floor().clamp(0, text.length);
    return CharacterRange.at(text, 0, end).current;
  }

  @override
  Widget build(BuildContext context) {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
    final style = AssistantMarkdownStyle.of(context);
    if (_builtStyle == null ||
        _builtStyle!.body != style.body ||
        _builtStyle!.colors.dark != style.colors.dark) {
      _built.clear();
      _builtStyle = style;
    }
    final visible = _visible;
    final revealing = visible.length < widget.text.length || _settled < 1;
    final chunks = markdownChunks(visible);
    // The last chunk is still growing while more text is to show or come.
    final growing = widget.writing || visible.length < widget.text.length;
    final renderer = _MarkdownRenderer(style, widget.onLink, _recognizers);
    final caret = widget.caret && !_reduced
        ? const WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _Caret(),
          )
        : null;
    final fade = revealing && !_reduced ? _Fade(_fadeCount, _settled) : null;

    final children = <Widget>[];
    for (final (index, chunk) in chunks.indexed) {
      final last = index == chunks.length - 1;
      Widget built;
      if (last && (growing || fade != null || caret != null)) {
        final blocks = MarkdownParser(
          open: growing,
          refs: widget.refs,
        ).parse(chunk);
        built = renderer.blocks(blocks, trailing: caret, fade: fade);
        if (_built.length > index) _built.removeRange(index, _built.length);
      } else if (index < _built.length && _built[index].$1 == chunk) {
        built = _built[index].$2;
      } else {
        // Links in a finished chunk keep their recognizers in their own
        // widget.
        built = AssistantMarkdown(
          text: chunk,
          style: style,
          onLink: widget.onLink,
          refs: widget.refs,
        );
        if (_built.length > index) _built.removeRange(index, _built.length);
        _built.add((chunk, built));
      }
      if (index > 0) children.add(SizedBox(height: style.blockGap));
      children.add(built);
    }
    if (children.isEmpty) {
      return caret == null
          ? const SizedBox.shrink()
          : Text.rich(TextSpan(children: [caret]), style: style.body);
    }
    if (children.length == 1) return children.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// The caret after text that is being written.
class _Caret extends StatefulWidget {
  const _Caret();

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = AssistantColors.of(context).accent;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _blink,
        builder: (context, child) =>
            Opacity(opacity: _blink.value < .5 ? 1 : 0, child: child),
        child: Container(
          width: 2,
          height: 16,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      ),
    );
  }
}
