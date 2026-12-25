import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:flutter/material.dart';

/// AI's notes on a posting, written in a little markdown: headings, bullet
/// and numbered lines, and bold words.
class VolunteerAiDetails extends StatelessWidget {
  const VolunteerAiDetails(this.markdown, {super.key});

  final String markdown;

  static final _heading = RegExp(r'^#{1,6}\s+(.*)$');
  static final _bullet = RegExp(r'^[-*•]\s+(.*)$');
  static final _numbered = RegExp(
    '^(\\d{1,2}(?:\\)|\\.(?!${JobText.dayOfMonth})))\\s+(.*)\$',
  );
  static final _bold = RegExp(r'\*\*(.+?)\*\*');

  @override
  Widget build(BuildContext context) {
    final body = TextStyle(
      color: context.colors.text,
      fontSize: 14,
      height: 1.7,
    );
    final lines = [for (final line in markdown.split('\n')) line.trim()];
    // The room a character takes before an item, as large as the text.
    final room = 9 * MediaQuery.textScalerOf(context).scale(14) / 14;
    // The longest number sets the room of all, so that their texts line up.
    final longest = lines
        .map((line) => _numbered.firstMatch(line)?.group(1)!.length ?? 0)
        .fold(2, math.max);
    final children = <Widget>[];
    for (final line in lines) {
      if (line.isEmpty) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 6));
        continue;
      }
      if (_heading.firstMatch(line) case final match?) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 6));
        children.add(
          Text(
            _plain(match.group(1)!),
            style: body.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (_bullet.firstMatch(line) case final match?) {
        children.add(_item('•', match.group(1)!, body, width: room * 2));
      } else if (_numbered.firstMatch(line) case final match?) {
        children.add(
          _item(match.group(1)!, match.group(2)!, body, width: room * longest),
        );
      } else {
        children.add(Text.rich(_spans(line, body)));
      }
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _item(
    String marker,
    String text,
    TextStyle style, {
    required double width,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: width,
        child: Text(marker, style: style),
      ),
      Expanded(child: Text.rich(_spans(text, style))),
    ],
  );

  static TextSpan _spans(String text, TextStyle style) {
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in _bold.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      start = match.end;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return TextSpan(style: style, children: spans);
  }

  static String _plain(String text) => text.replaceAll('**', '');
}
