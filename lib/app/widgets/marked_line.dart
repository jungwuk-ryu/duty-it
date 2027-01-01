import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:flutter/material.dart';

/// One thing in a line behind its mark, with what to do about it at the end.
class MarkedLine extends StatelessWidget {
  const MarkedLine({
    super.key,
    required this.mark,
    required this.text,
    this.button,
    this.trailing,
    this.title,
  });

  final Widget mark;

  /// What it is about, where the line has to say so itself.
  final String? title;
  final String text;

  /// Goes below where large text leaves it no room.
  final Widget? button;

  /// Small enough to stay where it is.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = this.title;
    final isStacked = stacksForText(context);
    final line = Row(
      spacing: 12,
      children: [
        mark,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Text(
                  AppUtils.keepWords(title),
                  semanticsLabel: title,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
              Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                maxLines: isStacked ? 3 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: title == null ? colors.secondaryText : colors.muted,
                  fontSize: title == null ? 15 : 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        if (!isStacked) ?button,
        ?trailing,
      ],
    );
    return isStacked && button != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [line, ?button],
          )
        : line;
  }
}
