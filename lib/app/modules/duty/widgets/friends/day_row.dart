import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:flutter/material.dart';

/// A day in a list, with what there is about it: [title] under the [mark], and
/// [child] below.
class DayRow extends StatelessWidget {
  const DayRow({
    super.key,
    required this.day,
    required this.today,
    required this.title,
    required this.child,
    required this.spoken,
    this.isSettled = false,
    this.hasMonth = false,
    this.mark,
    this.titleLines,
    this.trailing,
    required this.onTap,
  });

  final DateTime day;
  final DateTime today;
  final String title;
  final Widget child;

  /// What a screen reader says after the date.
  final List<String> spoken;

  /// Whether the date stands out, as that of something that will take place.
  final bool isSettled;

  /// Whether the date says which month it is in, where that is not plain.
  final bool hasMonth;
  final Widget? mark;

  /// How many lines [title] may take. Null for as many as it needs.
  final int? titleLines;

  /// Something else to do about it, in place of the sign that it opens.
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    final row = _row(context);
    return trailing == null
        ? row
        : Row(
            spacing: 10,
            children: [
              Expanded(child: row),
              trailing,
            ],
          );
  }

  Widget _row(BuildContext context) {
    final colors = context.colors;
    final least = hasMonth ? 52.0 : 46.0;
    return Semantics(
      container: true,
      button: true,
      label: [DutyWords.dateWithWeekday(day), ...spoken].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: MediaQuery.textScalerOf(context)
                    .scale(least)
                    .clamp(least, least + 14),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: isSettled
                      ? DutyColors.of(context).okSurface
                      : colors.mutedSurface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: StripDate(
                  day,
                  today: today,
                  size: 17,
                  hasMonth: hasMonth,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (mark case final mark?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: mark,
                      ),
                    Text(
                      AppUtils.keepWords(title),
                      maxLines: titleLines,
                      overflow: titleLines == null
                          ? null
                          : TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.2,
                        height: 1.4,
                      ),
                    ),
                    child,
                  ],
                ),
              ),
              if (trailing == null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.muted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
