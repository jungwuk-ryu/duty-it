import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// The schedule widget as it will look at home, with the person's own next
/// date. Before they have one, it shows where it will go.
class ScheduleWidgetPreview extends StatelessWidget {
  const ScheduleWidgetPreview({
    super.key,
    required this.schedule,
    this.hidesNames = false,
    this.now,
  });

  static const size = 156.0;

  final WidgetSchedule? schedule;
  final bool hidesNames;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final now = this.now ?? DateTime.now();
    final item = schedule?.upcoming(now);
    final next = item?.next(now);
    return HomeWidgetSurface(
      width: size,
      height: size,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _header(context, '내 일정')),
              if (next != null)
                Text(
                  schedule!.isCut
                      ? '${WidgetSchedule.maxItems}+'
                      : '${schedule!.items.length}건',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (item == null || next == null) ...[
            const Spacer(),
            const _Bar(width: 70, height: 26),
            const SizedBox(height: 10),
            const _Bar(width: 104),
            const Spacer(flex: 2),
            const _Bar(width: 120),
          ] else ...[
            Text(
              WidgetDayText.relative(next.daysLeft),
              style: TextStyle(
                color: next.daysLeft <= 3 ? colors.accent : colors.text,
                fontSize: 32,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                height: 1.2,
              ),
            ),
            Text(
              '${WidgetDayText.kind(item, next, hidesName: hidesNames)} · ${next.dayText}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.muted, fontSize: 12, height: 1.4),
            ),
            const Spacer(),
            Text(
              hidesNames ? WidgetDayText.hiddenTitle(next) : item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The new-postings widget as it will look at home, with postings the job
/// list has now.
class NewJobsWidgetPreview extends StatelessWidget {
  const NewJobsWidgetPreview({
    super.key,
    required this.regions,
    required this.facilities,
    required this.jobs,
    this.hidesNames = false,
  });

  final Set<WorkRegion> regions;
  final Set<FacilityType> facilities;
  final List<JobPosting> jobs;
  final bool hidesNames;

  static const _rows = 3;

  @override
  Widget build(BuildContext context) {
    final shown = jobs.take(_rows).toList(growable: false);
    return HomeWidgetSurface(
      width: 320,
      height: 152,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _header(context, WidgetText.newJobsTitle(regions, facilities)),
          for (var index = 0; index < _rows; index++)
            if (index < shown.length)
              _row(context, shown[index])
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bar(width: 190 - index * 24),
                  const SizedBox(height: 6),
                  _Bar(width: 130 - index * 10, height: 8),
                ],
              ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, JobPosting job) {
    final colors = context.colors;
    final place = JobListSummary.location(job.locationText);
    final deadline = job.deadline?.seoulWallTime;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          hidesNames
              ? '$place ${job.facilityType.displayName}'
              : WidgetText.cleanTitle(job.title, job.companyName),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.text,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        Text(
          [
            if (!hidesNames) ...[
              WidgetText.organization(job.companyName),
              place,
            ],
            if (deadline != null) '${deadline.month}.${deadline.day}까지',
            ?WidgetText.openEnd(job),
          ].where((part) => part.isNotEmpty).join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: colors.muted, fontSize: 11, height: 1.3),
        ),
      ],
    );
  }
}

Widget _header(BuildContext context, String text) => Text(
  text,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
    color: context.colors.secondaryText,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  ),
);

/// What a widget says while it has nothing to show.
class HomeWidgetNotice extends StatelessWidget {
  const HomeWidgetNotice({
    super.key,
    required this.header,
    required this.title,
    required this.text,
  });

  final String header;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _header(context, header),
      const SizedBox(height: 10),
      Image.asset(Assets.icons.logo.path, width: 28),
      const Spacer(),
      Text(
        title,
        style: TextStyle(
          color: context.colors.text,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        text,
        style: TextStyle(
          color: context.colors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
      ),
    ],
  );
}

/// Where the app shows what the phone will. It follows the phone's look, even
/// when the app keeps a theme of its own.
class PreviewStage extends StatelessWidget {
  const PreviewStage({super.key, required this.child});

  final Widget child;

  static ThemeData themeOf(BuildContext context) =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark
      ? AppTheme.dark
      : AppTheme.light;

  @override
  Widget build(BuildContext context) => Theme(
    data: themeOf(context),
    child: Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        decoration: BoxDecoration(
          color: context.colors.mutedSurface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      ),
    ),
  );
}

/// A widget's card. Its text keeps its size, as the preview is a picture of
/// the home screen, and is read out as one.
class HomeWidgetSurface extends StatelessWidget {
  const HomeWidgetSurface({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    this.padding = const EdgeInsets.all(15),
    this.background,
    this.label = '위젯 미리보기',
  });

  final double width;

  /// As high as the [child] if null.
  final double? height;
  final EdgeInsets padding;

  /// In place of the plain card.
  final Widget? background;

  /// What it is read out as.
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: label,
      container: true,
      excludeSemantics: true,
      child: MediaQuery.withNoTextScaling(
        child: Container(
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: dark ? const Color(0x47000000) : const Color(0x141F2937),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            fit: height == null ? StackFit.passthrough : StackFit.expand,
            children: [
              ?background,
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stands for text that is not there yet.
class _Bar extends StatelessWidget {
  const _Bar({required this.width, this.height = 11});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(height / 2),
    ),
  );
}
