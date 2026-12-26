import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:flutter/material.dart';

/// A line of the job list, of saved jobs and of an employer's openings: its
/// shifts, and whose they are beside them.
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
    final listing = JobListing.of(job);
    return ListingTile(
      when: JobRosterCell(roster: listing.roster),
      whenWidth: JobRosterCell.widthOf(context),
      details: _Details(
        listing: listing,
        showsEmployer: _leadsWithEmployer(listing),
      ),
      spoken: _spoken(listing),
      isBookmarked: job.isBookmarked,
      onTap: onTap,
      onBookmarkTap: onBookmarkTap,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showsEmployer) ...[
          ListingLead(listing.employer, maxLines: 1),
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
          ListingLead(listing.title),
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
        ListingFacts(
          [
            (JobListSummary.location(job.locationText), ListingTone.plain),
            listing.newcomers.label,
            listing.deadline,
          ],
          leading: switch (job.distanceKm) {
            final km? => _Distance(km: km),
            null => null,
          },
        ),
      ],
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
  Widget build(BuildContext context) => ListingTilesLoading(
    label: '공고를 불러오고 있어요',
    whenWidth: JobRosterCell.widthOf(context),
    count: count,
  );
}
