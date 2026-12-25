import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_shift_timeline.dart';
import 'package:duty_it/app/widgets/expandable_text.dart';
import 'package:flutter/material.dart';

/// When one works: the shifts on a clock, and how many days they add up to.
class JobDetailHours extends StatelessWidget {
  const JobDetailHours({super.key, required this.hours});

  final JobWorkHours hours;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = hours.text;
    final counts = [
      // The headline says these when there is no more to tell.
      if (!hours.isOnlyWeek) ...[
        if (hours.daysPerWeek case final days?) ('근무일', '주 $days일'),
        if (hours.hoursPerWeek case final time?) ('평균 근무', '주 $time시간'),
      ],
      if (hours.monthlyOffs case final offs?) ('한 달 오프', '$offs개'),
      if (hours.monthlyNights case final nights?) ('한 달 나이트', '$nights개'),
    ];
    final isBoxed = hours.shifts.isNotEmpty || counts.isNotEmpty;
    final otherwise = hours.otherwise;
    if (!isBoxed && text == null && otherwise == null) {
      return JobDetailSection(
        part: JobDetailPart.hours,
        headline: hours.headline,
      );
    }
    return JobDetailSection(
      part: JobDetailPart.hours,
      headline: hours.headline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (otherwise != null)
            Padding(
              padding: EdgeInsets.only(
                bottom: isBoxed || text != null ? 14 : 0,
              ),
              child: JobDetailCaution(JobText.inText(otherwise)),
            ),
          if (isBoxed)
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.mutedSurface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hours.shifts.isNotEmpty)
                      JobShiftTimeline(shifts: hours.shifts),
                    if (hours.shifts.isNotEmpty && counts.isNotEmpty)
                      Divider(height: 33, thickness: 1, color: colors.border),
                    if (counts.isNotEmpty) _Counts(counts),
                  ],
                ),
              ),
            ),
          if (text != null)
            Padding(
              padding: EdgeInsets.only(top: isBoxed ? 16 : 0),
              child: hours.isUnclear
                  ? Text(
                      '${otherwise == null ? '공고에는' : '등록된 근무 시간에는'} '
                      '$text만 적혀 있어요. '
                      '실제 근무 시간은 지원하기 전에 확인해 보세요.',
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 14.5,
                        height: 1.6,
                      ),
                    )
                  : ExpandableText(
                      text,
                      lines: 5,
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 14.5,
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Numbers side by side, wrapping where large text needs the room.
class _Counts extends StatelessWidget {
  const _Counts(this.counts);

  final List<(String, String)> counts;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final fits = constraints.maxWidth / counts.length >= 72 * scale;
        final columns = fits ? counts.length : 2;
        return Wrap(
          runSpacing: 14,
          children: [
            for (final (label, value) in counts)
              SizedBox(
                width: constraints.maxWidth / columns,
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        value,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.2,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
