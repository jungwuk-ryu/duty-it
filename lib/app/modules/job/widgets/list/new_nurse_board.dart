import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/skeleton_box.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Hospitals recruiting new nurses now, down a line of the days they close.
/// It leaves without a word when there are none to show.
class NewNurseBoard extends StatefulWidget {
  const NewNurseBoard({
    super.key,
    required this.controller,
    required this.recruitments,
    this.isShort = false,
  });

  final JobViewController controller;
  final NewNurseJobsController recruitments;

  /// Starts with fewer of them, for a place beside something lower.
  final bool isShort;

  @override
  State<NewNurseBoard> createState() => _NewNurseBoardState();
}

class _NewNurseBoardState extends State<NewNurseBoard> {
  bool _showsAll = false;

  /// The regions without any that the person has looked past.
  Set<WorkRegion>? _lookedPast;

  final _moreKey = GlobalKey();

  double? get _moreTop {
    final box = _moreKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.localToGlobal(Offset.zero).dy;
  }

  /// Folding it up keeps the button where it was, and with it the place on
  /// the page.
  void _toggle() {
    final before = _moreTop;
    final position = Scrollable.maybeOf(context)?.position;
    setState(() => _showsAll = !_showsAll);
    if (_showsAll || before == null || position == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final after = _moreTop;
      if (after == null || !position.hasContentDimensions) return;
      position.jumpTo(
        (position.pixels + after - before).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    if (!widget.controller.showsRecruitments) return const SizedBox.shrink();
    final filter = widget.controller.filter;
    if (widget.recruitments.jobs == null) {
      // Asked for only once somebody has the list that shows them.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.recruitments.loadOnce();
      });
      return widget.recruitments.hasFailed
          ? const SizedBox.shrink()
          : const _Frame(child: _Loading());
    }

    final here = widget.recruitments.matching(filter);
    final everywhere = widget.recruitments.matching(
      filter.copyWith(workRegions: const {}),
    );
    // Those who have not said they are new do not miss what is not there.
    final isForNewcomers = filter.careerFilters.isNotEmpty;
    if (here.isEmpty && (everywhere.isEmpty || !isForNewcomers)) {
      return const SizedBox.shrink();
    }
    if (here.isEmpty && !setEquals(_lookedPast, filter.workRegions)) {
      return _Frame(
        child: _NoneHere(
          filter: filter,
          elsewhere: everywhere.length,
          onLookEverywhere: () =>
              setState(() => _lookedPast = filter.workRegions),
        ),
      );
    }

    final jobs = here.isEmpty ? everywhere : here;
    // Postings of one hospital are told apart by their titles.
    final count = <String, int>{};
    for (final job in jobs) {
      final employer = JobListing.of(job.value).employer;
      count[employer] = (count[employer] ?? 0) + 1;
    }
    final few = isForNewcomers && !widget.isShort ? 5 : 3;
    // One more is shown rather than hidden behind a button of its own.
    final shown = _showsAll || jobs.length <= few + 1
        ? jobs
        : jobs.sublist(0, few);
    return _Frame(
      note: here.isEmpty ? '전국에서 마감이 가까운 순서예요' : '마감이 가까운 순서예요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, job) in shown.indexed)
            _Recruitment(
              key: ValueKey(job.value.id),
              job: job,
              isFirst: index == 0,
              isLast: index == shown.length - 1,
              showsTitle: count[JobListing.of(job.value).employer]! > 1,
              startsDay:
                  index == 0 ||
                  _Day.of(shown[index - 1].value) != _Day.of(job.value),
              onTap: () => widget.controller.openJobDetail(job),
              onBookmarkTap: () {
                HapticFeedback.mediumImpact();
                widget.controller.onBookmarkButtonClick(job);
              },
            ),
          if (jobs.length > few + 1)
            _More(
              key: _moreKey,
              label: _showsAll ? '접기' : '${jobs.length - few}건 더 보기',
              isOpen: _showsAll,
              onTap: _toggle,
            ),
        ],
      ),
    );
  });
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child, this.note});

  final Widget child;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Material(
        color: colors.subtleSurface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '지금 신규 간호사를 뽑는 곳',
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.4,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (note case final note?)
                      Text(
                        note,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                  ],
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// A hospital on the line, with the day it closes to the left.
class _Recruitment extends StatelessWidget {
  const _Recruitment({
    super.key,
    required this.job,
    required this.isFirst,
    required this.isLast,
    required this.startsDay,
    required this.showsTitle,
    required this.onTap,
    required this.onBookmarkTap,
  });

  final Rx<JobPosting> job;
  final bool isFirst;
  final bool isLast;

  /// The day is told once for all that close on it.
  final bool startsDay;
  final bool showsTitle;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  /// With larger text the day goes above the hospital, which needs the width.
  static bool _stacks(BuildContext context, double width) =>
      width - _dayWidthOf(context) - _lineWidth - _bookmarkRoom <
      MediaQuery.textScalerOf(context).scale(110);

  static double _dayWidthOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(56);

  static const double _lineWidth = 26;
  static const double _bookmarkRoom = 36;
  static const double _above = 11;

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final job = this.job.value;
    final listing = JobListing.of(job);
    final hasName = listing.employer.isNotEmpty;
    final showsTitle = this.showsTitle && hasName;
    final name = hasName ? listing.employer : listing.title;
    final newcomers = listing.newcomers;
    final audience = switch (newcomers.label) {
      // Here it matters more than the experience it also takes.
      (_, ListingTone.plain || ListingTone.missing)
          when newcomers.isRecruitment =>
        ('신규 채용', ListingTone.open),
      final label => label,
    };
    final place = JobListSummary.location(job.locationText);

    return Stack(
      children: [
        Semantics(
          button: true,
          label: [
            name,
            if (showsTitle) listing.title,
            place,
            audience.$1,
            listing.deadline.$1,
          ].join(', '),
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacks = _stacks(context, constraints.maxWidth);
                  final day = startsDay ? _Day(job: job, inline: stacks) : null;
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!stacks)
                          SizedBox(
                            width: _dayWidthOf(context),
                            child: Padding(
                              padding: const EdgeInsets.only(top: _above),
                              child: day,
                            ),
                          ),
                        SizedBox(
                          width: 20,
                          child: CustomPaint(painter: _painter(context)),
                        ),
                        const SizedBox(width: _lineWidth - 20),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              0,
                              _above,
                              _bookmarkRoom,
                              _above,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (stacks) ?day,
                                Text(
                                  AppUtils.keepWords(name),
                                  style: TextStyle(
                                    color: colors.text,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -.2,
                                    height: 1.4,
                                  ),
                                ),
                                if (showsTitle)
                                  Text(
                                    AppUtils.keepWords(listing.title),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.secondaryText,
                                      fontSize: 13.5,
                                      height: 1.45,
                                    ),
                                  ),
                                const SizedBox(height: 1),
                                _facts(
                                  context,
                                  place,
                                  audience,
                                  // A narrow column breaks between words.
                                  keep: stacks
                                      ? AppUtils.keepWords
                                      : AppUtils.keepWhole,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 4,
          child: IconButton(
            tooltip: job.isBookmarked ? '북마크 해제' : '북마크 저장',
            onPressed: onBookmarkTap,
            icon: Icon(
              job.isBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              size: 20,
              color: job.isBookmarked ? colors.accent : colors.muted,
            ),
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  });

  _LinePainter _painter(BuildContext context) {
    final colors = context.colors;
    return _LinePainter(
      line: colors.border,
      dot: _Day.isUrgent(job.value) ? colors.accent : colors.disabled,
      // The middle of the first line of text, a day or a hospital.
      dotTop: _above + MediaQuery.textScalerOf(context).scale(10.5),
      isFirst: isFirst,
      isLast: isLast,
      isSmall: !startsDay,
    );
  }

  Widget _facts(
    BuildContext context,
    String place,
    ListingLabel audience, {
    required String Function(String) keep,
  }) {
    final colors = context.colors;
    return Text.rich(
      TextSpan(
        text: '${keep(place)}\u00A0· ',
        children: [
          TextSpan(
            text: keep(audience.$1),
            style: audience.$2 == ListingTone.open
                ? TextStyle(color: colors.positive, fontWeight: FontWeight.w600)
                : null,
          ),
        ],
      ),
      style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.45),
    );
  }
}

/// `3일 뒤` over `12.25 금`, or how a posting without a day ends.
class _Day extends StatelessWidget {
  const _Day({required this.job, required this.inline});

  final JobPosting job;

  /// Both on one line, where they go above the hospital.
  final bool inline;

  static bool isUrgent(JobPosting job) =>
      JobListing.of(job).deadline.$2 == ListingTone.urgent;

  static (String lead, String rest) of(JobPosting job) {
    if (JobListing.of(job).deadline.$2 == ListingTone.unsure) {
      return ('마감일', '확인 필요');
    }
    final day = job.deadline?.seoulWallTime;
    if (day == null) {
      return switch (job.closing) {
        JobCloseType.onHire => ('채용 시', '마감'),
        JobCloseType.ongoing => ('상시', '채용'),
        JobCloseType.fixed || JobCloseType.unknown => ('마감일', '미등록'),
      };
    }
    return (
      switch (job.daysLeft!) {
        0 => '오늘',
        1 => '내일',
        final days => '$days일 뒤',
      },
      '${day.month}.${day.day} ${AppUtils.weekDay2Text(day.weekday)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (lead, rest) = of(job);
    final parts = [
      Text(
        lead,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: isUrgent(job)
              ? colors.accent
              : job.deadline == null
              ? colors.muted
              : colors.text,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: -.3,
          height: 1.5,
        ),
      ),
      Text(
        rest,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: colors.muted,
          fontSize: 12,
          letterSpacing: -.2,
          height: 1.45,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ];
    return inline
        ? Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: parts,
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: parts);
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.line,
    required this.dot,
    required this.dotTop,
    required this.isFirst,
    required this.isLast,
    required this.isSmall,
  });

  final Color line;
  final Color dot;

  /// Where the dot's middle is, beside the first line of text.
  final double dotTop;
  final bool isFirst;
  final bool isLast;
  final bool isSmall;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1.5;
    if (!isFirst) canvas.drawLine(Offset(x, 0), Offset(x, dotTop), paint);
    if (!isLast) {
      canvas.drawLine(Offset(x, dotTop), Offset(x, size.height), paint);
    }
    canvas.drawCircle(
      Offset(x, dotTop),
      isSmall ? 2.5 : 4,
      Paint()..color = dot,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      line != old.line ||
      dot != old.dot ||
      dotTop != old.dotTop ||
      isFirst != old.isFirst ||
      isLast != old.isLast ||
      isSmall != old.isSmall;
}

class _More extends StatelessWidget {
  const _More({
    super.key,
    required this.label,
    required this.isOpen,
    required this.onTap,
  });

  final String label;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          foregroundColor: colors.secondaryText,
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 3),
            Transform.rotate(
              angle: isOpen ? math.pi : 0,
              child: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nobody here recruits, but others do: a student may well move for a job.
class _NoneHere extends StatelessWidget {
  const _NoneHere({
    required this.filter,
    required this.elsewhere,
    required this.onLookEverywhere,
  });

  final JobFilter filter;
  final int elsewhere;
  final VoidCallback onLookEverywhere;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppUtils.keepWords(
              '${JobConditionWords.where(filter)} '
              '${JobConditionWords.what(filter.facilityTypes)}에서는 '
              '찾지 못했어요.',
            ),
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          TextButton(
            onPressed: onLookEverywhere,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 44),
              foregroundColor: colors.accent,
            ),
            child: Text(
              '전국 공고 $elsewhere건 보기',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final color = context.colors.border;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (final width in const [150.0, 110.0, 130.0])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SkeletonBox(height: 34, width: 44, color: color),
                  const SizedBox(width: 38),
                  SkeletonBox(height: 34, width: width, color: color),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
