import 'package:duty_it/app/core/candidacy/candidacy_standing.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_words.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// The way of an application from left to right: what is behind, what comes
/// next, and each with its day.
class CandidacyTrack extends StatelessWidget {
  const CandidacyTrack(this.standing, {super.key});

  final CandidacyStanding standing;

  static const _line = 3.0;

  @override
  Widget build(BuildContext context) {
    final stops = standing.stops;
    final spoken = [
      for (final stop in stops)
        '${stop.label} ${switch (stop.days) {
          final days? => CandidacyWords.days(days),
          null when stop.isOver => '지남',
          null => '아직 몰라요',
        }}',
    ].join(', ');
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: stacksForText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [for (final stop in stops) _StopLine(stop)],
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final column = constraints.maxWidth / stops.length;
                final colors = context.colors;
                final motion = DuoMotion.durationOf(context) == Duration.zero
                    ? Duration.zero
                    : const Duration(milliseconds: 420);
                Widget line(double length, Color color) => Positioned(
                  left: column / 2,
                  top: (StopDot.size - _line) / 2,
                  height: _line,
                  width: column * (stops.length - 1),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AnimatedContainer(
                      duration: motion,
                      curve: Curves.easeOutCubic,
                      width: column * length,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(_line / 2),
                      ),
                    ),
                  ),
                );
                return Stack(
                  children: [
                    line(stops.length - 1, colors.border),
                    line(standing.progress, colors.violet),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final stop in stops)
                          Expanded(child: _StopColumn(stop)),
                      ],
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// Where a stop is on the way: a check behind, a ring for what comes next, and
/// an empty one ahead.
class StopDot extends StatelessWidget {
  const StopDot({super.key, required this.isOver, required this.isNext});

  final bool isOver;
  final bool isNext;

  static const size = 16.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isOver ? colors.violet : colors.surface,
        shape: BoxShape.circle,
        border: isOver
            ? null
            : Border.all(
                color: isNext ? colors.violet : colors.border,
                width: isNext ? 4.5 : 3,
              ),
      ),
      child: isOver
          ? Icon(Icons.check_rounded, size: 12, color: colors.surface)
          : null,
    );
  }
}

String _dateOf(CandidacyStop stop) => switch (stop.days) {
  final days? => CandidacyWords.shortDays(days),
  null when stop.isOver => '지남',
  null => '아직',
};

class _StopColumn extends StatelessWidget {
  const _StopColumn(this.stop);

  final CandidacyStop stop;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isNext = stop.isNext;
    Text text(String words, {required bool isDate}) => Text(
      words,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        color: isNext
            ? colors.text
            : isDate && stop.days != null
            ? colors.secondaryText
            : colors.muted,
        fontSize: isDate ? 13 : 12,
        fontWeight: isNext
            ? FontWeight.w800
            : isDate
            ? FontWeight.w600
            : FontWeight.w500,
        letterSpacing: -.2,
        height: 1.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Column(
      children: [
        StopDot(isOver: stop.isOver, isNext: isNext),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: text(stop.label, isDate: false),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: text(_dateOf(stop), isDate: true),
        ),
      ],
    );
  }
}

/// The same on a line of its own, for large text.
class _StopLine extends StatelessWidget {
  const _StopLine(this.stop);

  final CandidacyStop stop;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      color: stop.isNext ? colors.text : colors.muted,
      fontSize: 13,
      fontWeight: stop.isNext ? FontWeight.w800 : FontWeight.w600,
      height: 1.4,
    );
    return Row(
      children: [
        StopDot(isOver: stop.isOver, isNext: stop.isNext),
        const SizedBox(width: 10),
        Expanded(child: Text(stop.label, style: style)),
        const SizedBox(width: 8),
        Text(_dateOf(stop), style: style),
      ],
    );
  }
}
