import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/detail_action_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The bookmark and the way to the posting itself, which is where one
/// applies.
class JobDetailBottomBar extends StatelessWidget {
  const JobDetailBottomBar({
    super.key,
    required this.job,
    required this.takesWork24,
    this.isLoading = false,
    this.hasFailed = false,
    required this.onBookmarkTap,
    required this.onOpenPosting,
    this.question,
  });

  final JobPosting job;

  /// Whether one can apply on Work24, and not only read the posting there.
  final bool takesWork24;

  /// Whether the posting, and its link with it, is on its way or did not come.
  final bool isLoading;
  final bool hasFailed;
  final VoidCallback onBookmarkTap;
  final VoidCallback onOpenPosting;

  /// Asked above the rest once they come back from the posting.
  final Widget? question;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasPosting = job.externalPostingUri != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: AdaptiveContent(
          screenLeft: MediaQuery.paddingOf(context).left,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppAnimatedSize(
                  child: question == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: question,
                        ),
                ),
                DetailActionBar(
                  isBookmarked: job.isBookmarked,
                  onBookmarkTap: () {
                    HapticFeedback.mediumImpact();
                    onBookmarkTap();
                  },
                  label: _label(hasPosting: hasPosting),
                  icon: hasPosting || isLoading
                      ? Icons.open_in_new_rounded
                      : Icons.link_off_rounded,
                  onPressed: hasPosting ? onOpenPosting : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _label({required bool hasPosting}) => switch (job.sourceType) {
    _ when !hasPosting && isLoading => '공고를 불러오고 있어요',
    _ when !hasPosting && hasFailed => '공고를 불러오지 못했어요',
    _ when !hasPosting => '공고 링크가 없어요',
    _ when job.isClosed => '공고 원문 보기',
    JobSourceType.work24 => takesWork24 ? '고용24에서 지원하기' : '고용24에서 공고 보기',
    JobSourceType.alio => '잡알리오에서 공고 보기',
    JobSourceType.saramin => '사람인에서 공고 보기',
    JobSourceType.hospital => '병원 채용 페이지 보기',
    JobSourceType.unknown => '공고 원문 보기',
  };
}
