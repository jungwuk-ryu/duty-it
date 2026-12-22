import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/widgets/listing_card.dart';
import 'package:flutter/material.dart';

/// Shared card for the job list and saved jobs.
class JobPostingTile extends StatelessWidget {
  final JobPosting job;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  const JobPostingTile({
    super.key,
    required this.job,
    required this.onTap,
    required this.onBookmarkTap,
  });

  @override
  Widget build(BuildContext context) {
    final facts = [
      JobListSummary.location(job.locationText),
      JobListSummary.career(job.careerText ?? ''),
      job.educationText,
      JobListSummary.salary(job.salaryText ?? ''),
    ].whereType<String>().where((value) => value.isNotEmpty).toList();
    final deadline = job.closeLabel.replaceFirst(RegExp(r'^D\s*-\s*'), 'D-');

    return ListingCard(
      label: deadline,
      labelHighlighted: deadline.startsWith('D-'),
      labelTrailing: switch (job.distanceKm) {
        final km? => _DistanceBadge(km: km),
        null => null,
      },
      subtitle: job.companyName,
      title: job.title,
      facts: facts,
      isBookmarked: job.isBookmarked,
      onTap: onTap,
      onBookmarkTap: onBookmarkTap,
    );
  }
}

/// How far the workplace is from where the phone was.
class _DistanceBadge extends StatelessWidget {
  const _DistanceBadge({required this.km});

  final double km;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '현재 위치에서 ${JobDistance.spoken(km)}',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: ShapeDecoration(
        color: context.colors.mutedSurface,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.near_me_rounded, size: 12, color: context.colors.accent),
          const SizedBox(width: 3),
          Text(
            JobDistance.label(km),
            style: TextStyle(
              color: context.colors.text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
  );
}
