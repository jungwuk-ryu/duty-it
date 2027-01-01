import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:flutter/material.dart';

/// A day in a list, with what there is about it: [title], and [child] below.
class DayRow extends StatelessWidget {
  const DayRow({
    super.key,
    required this.day,
    required this.today,
    required this.title,
    required this.child,
    required this.spoken,
    this.isSettled = false,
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
                width: MediaQuery.textScalerOf(context).scale(46).clamp(46, 60),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: isSettled
                      ? DutyColors.of(context).okSurface
                      : colors.mutedSurface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: StripDate(day, today: today, size: 17),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppUtils.keepWords(title),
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
              Icon(Icons.chevron_right_rounded, size: 20, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
