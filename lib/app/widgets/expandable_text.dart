import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Text that folds after [lines] lines, with a way to read on.
class ExpandableText extends StatefulWidget {
  const ExpandableText(this.text, {super.key, this.lines = 3, this.style});

  final String text;
  final int lines;

  /// Merged into the style of a page's body text.
  final TextStyle? style;

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      color: colors.text,
      fontSize: 15,
      height: 1.65,
    ).merge(widget.style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: widget.text,
            // Measure with the font the text is shown in.
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          maxLines: widget.lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        // Cut only where it can be opened: bold text, set on the phone, can
        // take a line more than was measured.
        final folded = overflows && !_expanded;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: folded ? widget.lines : null,
              overflow: folded ? TextOverflow.ellipsis : null,
            ),
            if (overflows)
              ReadMoreButton(
                expanded: _expanded,
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
          ],
        );
      },
    );
  }
}

/// Opens and folds long content under it.
class ReadMoreButton extends StatelessWidget {
  const ReadMoreButton({
    super.key,
    required this.expanded,
    required this.onPressed,
  });

  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 36),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: context.colors.secondaryText,
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: Text(expanded ? '접기' : '더 보기'),
  );
}
