import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:duty_it/app/core/utils/job_label.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:duty_it/app/widgets/skeleton_box.dart';
import 'package:flutter/material.dart';

/// A line of the job list, of saved jobs and of an employer's openings. It is
/// read the way a duty roster is: the shifts down the left, whose they are
/// beside them.
class JobPostingTile extends StatelessWidget {
  final JobPosting job;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  /// Off where every line is the same employer's, so the title leads, as it
  /// does for an employer without a name.
  final bool showsEmployer;

  const JobPostingTile({
    super.key,
    required this.job,
    required this.onTap,
    required this.onBookmarkTap,
    this.showsEmployer = true,
  });

  /// How far the line reaches past its text on either side, for a list to
  /// take off its own margin.
  static const double inset = 12;

  static const double _bookmarkSize = 44;

  /// With larger text the shifts go above the rest, which needs the width.
  static bool _stacks(BuildContext context, double width) =>
      width <
      JobRosterCell.widthOf(context) +
          MediaQuery.textScalerOf(context).scale(170);

  bool _leadsWithEmployer(JobListing listing) =>
      showsEmployer && listing.employer.isNotEmpty;

  /// The line as it is read out, the workplace first.
  String _spoken(JobListing listing) => [
    if (_leadsWithEmployer(listing)) listing.employer,
    listing.title,
    listing.roster.spoken,
    ?listing.pay,
    if (listing.isPayInDoubt) '급여 확인 필요',
    if (job.distanceKm case final km?) '현재 위치에서 ${JobDistance.spoken(km)}',
    JobListSummary.location(job.locationText),
    listing.newcomers.label.$1,
    listing.deadline.$1,
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final listing = JobListing.of(job);
    final roster = JobRosterCell(roster: listing.roster);
    final details = _Details(
      listing: listing,
      showsEmployer: _leadsWithEmployer(listing),
    );

    return Stack(
      children: [
        Semantics(
          button: true,
          label: _spoken(listing),
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: inset),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: LayoutBuilder(
                    builder: (context, constraints) =>
                        _stacks(context, constraints.maxWidth)
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 12,
                            children: [roster, details],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 14,
                            children: [
                              roster,
                              Expanded(child: details),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 0,
          child: IconButton(
            tooltip: job.isBookmarked ? '북마크 해제' : '북마크 저장',
            onPressed: onBookmarkTap,
            icon: Icon(
              job.isBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              size: 21,
              color: job.isBookmarked ? colors.accent : colors.muted,
            ),
            constraints: const BoxConstraints.tightFor(
              width: _bookmarkSize,
              height: _bookmarkSize,
            ),
            padding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.listing, required this.showsEmployer});

  final JobListing listing;
  final bool showsEmployer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final job = listing.job;
    final pay = listing.pay;
    final (eligibility, eligibilityTone) = listing.newcomers.label;
    final (deadline, deadlineTone) = listing.deadline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showsEmployer) ...[
          _lead(context, listing.employer, maxLines: 1),
          const SizedBox(height: 2),
          Text(
            AppUtils.keepWords(listing.title),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ] else
          _lead(context, listing.title, maxLines: 2),
        if (pay != null) ...[
          const SizedBox(height: 7),
          Text.rich(
            TextSpan(
              text: pay,
              children: [
                if (listing.isPayInDoubt)
                  TextSpan(
                    text: ' · 확인 필요',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            style: TextStyle(
              color: colors.text,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -.2,
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 5),
        Text.rich(
          TextSpan(
            children: [
              if (job.distanceKm case final km?) ...[
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: _Distance(km: km),
                ),
                const TextSpan(text: _between),
              ],
              TextSpan(
                text: AppUtils.keepWhole(
                  JobListSummary.location(job.locationText),
                ),
              ),
              const TextSpan(text: _between),
              _toned(context, eligibility, eligibilityTone),
              const TextSpan(text: _between),
              _toned(context, deadline, deadlineTone),
            ],
          ),
          style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.5),
        ),
      ],
    );
  }

  /// The dot stays with the fact before it, so a line starts with a fact.
  static const _between = '\u00A0· ';

  static Widget _lead(
    BuildContext context,
    String text, {
    required int maxLines,
  }) => Padding(
    // Clear of the bookmark.
    padding: const EdgeInsets.only(
      right: JobPostingTile._bookmarkSize - JobPostingTile.inset,
    ),
    child: Text(
      maxLines == 1 ? text : AppUtils.keepWords(text),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: context.colors.text,
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -.2,
        height: 1.4,
      ),
    ),
  );

  static TextSpan _toned(BuildContext context, String text, JobLabelTone tone) {
    final colors = context.colors;
    return TextSpan(
      text: AppUtils.keepWhole(text),
      style: switch (tone) {
        JobLabelTone.open => TextStyle(
          color: colors.positive,
          fontWeight: FontWeight.w600,
        ),
        JobLabelTone.urgent => TextStyle(
          color: colors.accent,
          fontWeight: FontWeight.w600,
        ),
        JobLabelTone.unsure => TextStyle(color: colors.text),
        JobLabelTone.plain || JobLabelTone.missing => null,
      },
    );
  }
}

/// How far the workplace is from where the phone was.
class _Distance extends StatelessWidget {
  const _Distance({required this.km});

  final double km;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.near_me_rounded, size: 12, color: context.colors.accent),
      const SizedBox(width: 2),
      Text(
        JobDistance.label(km),
        style: TextStyle(
          color: context.colors.text,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          height: 1.5,
        ),
      ),
    ],
  );
}

/// Lines of postings about to load.
class JobPostingTilesLoading extends StatelessWidget {
  const JobPostingTilesLoading({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '공고를 불러오고 있어요',
    child: Column(
      children: [
        for (var index = 0; index < count; index++)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: JobPostingTile.inset,
              vertical: 18,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                SkeletonBox(
                  height: 23,
                  width: JobRosterCell.widthOf(context),
                  radius: 6,
                ),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 9,
                    children: [
                      SkeletonBox(height: 18, width: 130),
                      SkeletonBox(height: 15),
                      SkeletonBox(height: 15, width: 160),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
