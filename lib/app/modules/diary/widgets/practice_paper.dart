import 'dart:math' as math;

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/practice_form.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/diary/widgets/written_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The colors of a form that comes out of a printer.
class _PaperLook {
  const _PaperLook.day()
    : ground = const Color(0xFFFFFFFF),
      label = const Color(0xFFF2F2F2),
      line = const Color(0xFFC4C4C6),
      ink = const Color(0xFF242323),
      quiet = const Color(0xFF6F6F73);

  const _PaperLook.night()
    : ground = const Color(0xFF2A2A2E),
      label = const Color(0xFF35363B),
      line = const Color(0xFF55565C),
      ink = const Color(0xFFEDEDF0),
      quiet = const Color(0xFFB0B1B8);

  static _PaperLook of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const _PaperLook.night()
      : const _PaperLook.day();

  final Color ground;
  final Color label;
  final Color line;
  final Color ink;
  final Color quiet;

  BoxDecoration get sheet => BoxDecoration(
    color: ground,
    borderRadius: BorderRadius.circular(6),
    border: Border.all(color: line.withValues(alpha: .7), width: .5),
    boxShadow: const [
      BoxShadow(
        color: Color(0x38000000),
        blurRadius: 18,
        spreadRadius: -10,
        offset: Offset(0, 8),
      ),
    ],
  );
}

/// The first sheet of a form as it will be handed in. The heading and what the
/// cells are called can be written over right there.
class PracticePaper extends StatelessWidget {
  const PracticePaper({
    super.key,
    required this.form,
    required this.page,
    required this.isCovered,
    required this.count,
    required this.onChanged,
  });

  final PracticeForm form;

  /// The first of the [count] days that go into it.
  final DiaryPage page;
  final bool isCovered;
  final int count;
  final ValueChanged<PracticeForm> onChanged;

  /// How far each further sheet shows below the one before.
  static const _step = 5.0;

  /// No more than so many of them do.
  static const _most = 2;

  @override
  Widget build(BuildContext context) {
    final look = _PaperLook.of(context);
    final below = math.min(count - 1, _most);
    return Stack(
      children: [
        for (var i = below; i > 0; i--)
          Positioned(
            left: _step * i,
            right: _step * i,
            bottom: _step * (below - i),
            height: 40,
            child: DecoratedBox(decoration: look.sheet),
          ),
        Container(
          margin: EdgeInsets.only(bottom: _step * below),
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 18),
          decoration: look.sheet,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PaperField(
                label: '제목',
                written: form.title ?? PracticeForm.firstTitle,
                hint: PracticeForm.firstTitle,
                most: PracticeForm.maxTitle,
                align: TextAlign.center,
                look: look,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
                onChanged: (text) => onChanged(form.titled(text)),
              ),
              _PaperField(
                label: '학번과 이름',
                written: form.owner,
                hint: '학번 · 이름 적기',
                most: PracticeForm.maxOwner,
                align: TextAlign.end,
                look: look,
                style: const TextStyle(fontSize: 13, height: 1.45),
                onChanged: (text) => onChanged(form.ownedBy(text)),
              ),
              const SizedBox(height: 4),
              LayoutBuilder(
                builder: (context, constraints) =>
                    _table(context, look, constraints.maxWidth),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _table(BuildContext context, _PaperLook look, double width) {
    final labels = math.min(
      MediaQuery.textScalerOf(context).scale(82),
      width * .4,
    );
    // Screen readers find the cells of a Table beside where they are, so that
    // these are rows of their own.
    return Container(
      foregroundDecoration: BoxDecoration(border: Border.all(color: look.line)),
      child: Stack(
        children: [
          // A cell is as high as the one beside it, whatever is in it.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: labels,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: look.label,
                border: Border(right: BorderSide(color: look.line)),
              ),
            ),
          ),
          Column(
            children: [
              for (final cell in FormCell.values)
                DecoratedBox(
                  key: ValueKey(cell),
                  decoration: BoxDecoration(
                    border: cell == FormCell.values.first
                        ? null
                        : Border(top: BorderSide(color: look.line)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: labels,
                        child: _PaperField(
                          label: '${cell.label} 칸 이름',
                          written: form.names[cell] ?? cell.label,
                          hint: cell.label,
                          most: PracticeForm.maxName,
                          look: look,
                          padding: _padding,
                          style: _style.copyWith(fontWeight: FontWeight.w700),
                          onChanged: (text) =>
                              onChanged(form.calling(cell, text)),
                        ),
                      ),
                      Expanded(
                        child: _Words(
                          PracticeForm.wordsIn(
                            cell,
                            page,
                            isCovered: isCovered,
                          ),
                          look: look,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static const _padding = EdgeInsets.symmetric(horizontal: 9, vertical: 9);
  static const _style = TextStyle(fontSize: 13, height: 1.5);
}

/// Something printed on the paper that can be written over.
class _PaperField extends StatefulWidget {
  const _PaperField({
    required this.label,
    required this.written,
    required this.hint,
    required this.most,
    required this.look,
    required this.style,
    required this.onChanged,
    this.align = TextAlign.start,
    this.padding = const EdgeInsets.symmetric(vertical: 5),
  });

  /// What a screen reader calls it.
  final String label;
  final String written;
  final String hint;
  final int most;
  final _PaperLook look;
  final TextStyle style;
  final ValueChanged<String> onChanged;
  final TextAlign align;
  final EdgeInsets padding;

  @override
  State<_PaperField> createState() => _PaperFieldState();
}

class _PaperFieldState extends State<_PaperField> with WrittenText {
  @override
  String get written => widget.written;

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: TextField(
      cursorOpacityAnimates: false,
      controller: text,
      focusNode: focus,
      onChanged: (text) {
        // It is also told when only the cursor moved.
        if (text != widget.written) widget.onChanged(text);
      },
      onTapUpOutside: (_) => focus.unfocus(),
      textAlign: widget.align,
      maxLength: widget.most,
      // As many lines as it takes, and yet none that somebody breaks.
      maxLines: null,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
      enableIMEPersonalizedLearning: false,
      style: widget.style.copyWith(color: widget.look.ink),
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: widget.style.copyWith(color: widget.look.quiet),
        hintMaxLines: 3,
        counterText: '',
        isDense: true,
        contentPadding: widget.padding,
        border: InputBorder.none,
      ),
    ),
  );
}

/// What stands in a cell. A long answer is not shown to its end here.
class _Words extends StatelessWidget {
  const _Words(this.text, {required this.look});

  final String text;
  final _PaperLook look;

  static const _most = 4;

  @override
  Widget build(BuildContext context) {
    final style = PracticePaper._style.copyWith(color: look.ink);
    if (text.isEmpty) {
      return Padding(
        padding: PracticePaper._padding,
        child: Text('빈칸', style: style.copyWith(color: look.quiet)),
      );
    }
    return Padding(
      padding: PracticePaper._padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final words = AppUtils.keepWords(text);
          final painter = TextPainter(
            text: TextSpan(
              text: words,
              style: DefaultTextStyle.of(context).style.merge(style),
            ),
            maxLines: _most,
            textScaler: MediaQuery.textScalerOf(context),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: constraints.maxWidth);
          final isCut = painter.didExceedMaxLines;
          painter.dispose();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                words,
                semanticsLabel: text,
                maxLines: _most,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
              if (isCut)
                Text(
                  AppUtils.keepWords('파일에는 전체 포함'),
                  semanticsLabel: '파일에는 전체 포함',
                  style: TextStyle(
                    color: look.quiet,
                    fontSize: 12,
                    height: 1.6,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
