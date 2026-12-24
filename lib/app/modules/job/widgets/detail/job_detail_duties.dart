import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_duties.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/expandable_text.dart';
import 'package:flutter/material.dart';

/// What the job is: the department, and the employer's description with its
/// own headings and lists, folded where it runs long.
class JobDetailDuties extends StatefulWidget {
  const JobDetailDuties({super.key, required this.duties});

  final JobDuties duties;

  @override
  State<JobDetailDuties> createState() => _JobDetailDutiesState();
}

class _JobDetailDutiesState extends State<JobDetailDuties> {
  bool _expanded = false;

  static const _foldedLines = 9;

  /// The room before an item, for the longest number of the list. It grows
  /// with the text, so that a number stays on one line.
  double _indentOf(BuildContext context) {
    final isLong = widget.duties.lines.any(
      (line) => (line.number?.length ?? 1) > 1,
    );
    final scaler = MediaQuery.textScalerOf(context);
    return (isLong ? 24 : 16) * scaler.scale(15) / 15;
  }

  @override
  Widget build(BuildContext context) {
    final JobDuties(:department, :lines) = widget.duties;
    return JobDetailSection(
      part: JobDetailPart.duties,
      headline: switch (department) {
        null => '이런 일을 해요',
        // "내과전담", "외과 PA"
        final role when role.endsWith('전담') => '$role으로 일해요',
        final role when role.endsWith('PA') => '$role로 일해요',
        final place => '$place에서 일해요',
      },
      child: lines.isEmpty
          ? null
          : LayoutBuilder(
              builder: (context, constraints) {
                final indent = _indentOf(context);
                final fits = _linesThatFit(
                  context,
                  constraints.maxWidth,
                  indent: indent,
                );
                final folds = fits < lines.length;
                final shown = _expanded ? lines.length : fits;
                // Employers leave a phone or an address in here.
                final text = SelectionArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < shown; i++)
                        _Line(
                          lines[i],
                          previous: i == 0 ? null : lines[i - 1],
                          indent: indent,
                          maxLines: folds && shown == 1 ? _foldedLines : null,
                        ),
                    ],
                  ),
                );
                final duration = DuoMotion.durationOf(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // AnimatedSize fails its layout when it is given no time.
                    if (duration == Duration.zero)
                      text
                    else
                      AnimatedSize(
                        duration: duration,
                        curve: DuoMotion.curve,
                        alignment: Alignment.topCenter,
                        child: text,
                      ),
                    if (folds)
                      ReadMoreButton(
                        expanded: _expanded,
                        onPressed: () => setState(() => _expanded = !_expanded),
                      ),
                  ],
                );
              },
            ),
    );
  }

  /// How many of the lines to show folded: whole ones, up to
  /// [_foldedLines] rows, and all of them when little would be left out.
  int _linesThatFit(
    BuildContext context,
    double width, {
    required double indent,
  }) {
    final lines = widget.duties.lines;
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    var rows = 0;
    var fits = 0;
    for (final (index, line) in lines.indexed) {
      final painter =
          TextPainter(
            text: TextSpan(style: base, children: [_Line.span(line, context)]),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout(
            maxWidth: line.kind == JobLineKind.item ? width - indent : width,
          );
      rows += painter.computeLineMetrics().length;
      painter.dispose();
      if (rows <= _foldedLines) fits = index + 1;
    }
    if (rows <= _foldedLines + 3) return lines.length;
    // A heading with nothing under it tells nothing.
    while (fits > 1 && lines[fits - 1].kind == JobLineKind.heading) {
      fits--;
    }
    return math.max(1, fits);
  }
}

class _Line extends StatelessWidget {
  const _Line(
    this.line, {
    required this.previous,
    required this.indent,
    this.maxLines,
  });

  final JobLine line;
  final JobLine? previous;
  final double indent;
  final int? maxLines;

  static TextSpan span(JobLine line, BuildContext context) {
    final colors = context.colors;
    final label = line.label;
    return TextSpan(
      style: TextStyle(
        color: line.kind == JobLineKind.heading
            ? colors.text
            : colors.secondaryText,
        fontSize: 15,
        fontWeight: line.kind == JobLineKind.heading ? FontWeight.w700 : null,
        height: 1.6,
      ),
      children: [
        if (label != null)
          TextSpan(
            text: '$label  ',
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w700),
          ),
        TextSpan(text: line.text),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Text.rich(
      span(line, context),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
    final previous = this.previous;
    final gap = previous == null
        ? 0.0
        : line.kind == JobLineKind.heading
        ? 18.0
        : previous.kind == JobLineKind.heading
        ? 6.0
        : 4.0;
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: line.kind != JobLineKind.item
          ? text
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: indent,
                  child: Text(
                    line.number == null ? '·' : '${line.number}.',
                    style: TextStyle(
                      color: context.colors.muted,
                      fontSize: line.number == null ? 15 : 13,
                      fontWeight: line.number == null
                          ? FontWeight.w900
                          : FontWeight.w600,
                      height: line.number == null ? 1.6 : 1.6 * 15 / 13,
                    ),
                  ),
                ),
                Expanded(child: text),
              ],
            ),
    );
  }
}
