import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_roster.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:flutter/material.dart';

/// A job's hours as a duty roster has them: a box each for the day, evening
/// and night shift, filled in where the job has it. A job that keeps to the
/// daytime has its hours in one box, and one that does not tell its hours
/// says so.
class JobRosterCell extends StatelessWidget {
  const JobRosterCell({super.key, required this.roster});

  final JobRoster roster;

  static const double _box = 23;
  static const double _gap = 3;

  /// Boxes grow with the text up to here, so they stay side by side.
  static TextScaler _scalerOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);

  static double widthOf(BuildContext context) =>
      _scalerOf(context).scale(_box) * 3 + _gap * 2;

  /// What a box of [shift] is filled with. Letters on it are in the text's
  /// color, which stands out from all three.
  static Color fillOf(BuildContext context, ShiftTime shift) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hue = switch (shift) {
      ShiftTime.day => colors.shiftDay,
      ShiftTime.evening => colors.shiftEvening,
      ShiftTime.night => colors.shiftNight,
    };
    return Color.alphaBlend(
      hue.withValues(alpha: isDark ? .42 : .26),
      colors.surface,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final height = _scalerOf(context).scale(_box);
    final times = roster.times;
    final wide = roster.hours ?? roster.words;

    return Semantics(
      label: roster.spoken,
      excludeSemantics: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: SizedBox(
          width: widthOf(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide != null)
                _Box(
                  height: height,
                  color: roster.hours == null
                      ? colors.mutedSurface
                      : fillOf(context, times.first),
                  child: Text(
                    wide,
                    maxLines: 1,
                    style: TextStyle(
                      color: roster.hours == null ? colors.muted : colors.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.2,
                      height: 1.2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              else
                Row(
                  spacing: _gap,
                  children: [
                    for (final shift in ShiftTime.values)
                      Expanded(
                        child: JobShiftBox(
                          shift: shift,
                          isFilled: times.contains(shift),
                          size: height,
                        ),
                      ),
                  ],
                ),
              if (roster.caption case final caption?)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 11.5,
                      letterSpacing: -.2,
                      height: 1.25,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One shift's box on the roster, with its letter where it is worked.
class JobShiftBox extends StatelessWidget {
  const JobShiftBox({
    super.key,
    required this.shift,
    required this.isFilled,
    required this.size,
  });

  final ShiftTime shift;
  final bool isFilled;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    child: _Box(
      height: size,
      color: isFilled
          ? JobRosterCell.fillOf(context, shift)
          : context.colors.mutedSurface,
      child: isFilled
          ? Text(
              shift.letter,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            )
          : null,
    ),
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.height, required this.color, this.child});

  final double height;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 2),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
    ),
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );
}
