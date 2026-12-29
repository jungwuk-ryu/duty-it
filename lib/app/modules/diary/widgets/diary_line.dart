import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:flutter/material.dart';

/// A day in one line, with the way to its page at the end.
class DiaryLine extends StatelessWidget {
  const DiaryLine({
    super.key,
    required this.mark,
    required this.text,
    required this.button,
    this.title,
  });

  final Widget mark;

  /// Which day it is, where the line has to say so itself.
  final String? title;
  final String text;
  final Widget button;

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
        if (!isStacked) button,
      ],
    );
    return isStacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [line, button],
          )
        : line;
  }
}
