import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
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
      subtitle: job.companyName,
      title: job.title,
      facts: facts,
      isBookmarked: job.isBookmarked,
      onTap: onTap,
      onBookmarkTap: onBookmarkTap,
    );
  }
}
