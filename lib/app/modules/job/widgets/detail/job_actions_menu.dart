import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/widgets/link_actions_menu.dart';
import 'package:flutter/material.dart';

class JobActionsMenu extends StatelessWidget {
  const JobActionsMenu({
    super.key,
    required this.job,
    required this.onBookmarkTap,
  });

  final JobPosting job;
  final Future<void> Function() onBookmarkTap;

  @override
  Widget build(BuildContext context) => LinkActionsMenu(
    tooltip: '채용 더보기',
    title: job.title,
    link: job.externalPostingUri,
    copiedMessage: '채용 링크를 복사했어요.',
    isBookmarked: job.isBookmarked,
    onBookmarkTap: onBookmarkTap,
  );
}
