import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/job_brief.dart';
import 'package:duty_it/app/modules/candidacy/widgets/posting_candidacy.dart';
import 'package:duty_it/app/modules/company/widgets/company_wash.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_actions_menu.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_application.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_bottom_bar.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_duties.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_footer.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_glance.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_hero.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_hours.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_media.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_place.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_record.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_requirements.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_terms.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

/// A job posting, led by the answers people open it for: what it pays, when
/// one works, whom it takes, on what contract and where. The employer's own
/// words follow in the parts those answers lead to.
class JobDetailView extends StatefulWidget {
  const JobDetailView({super.key, this.controller});

  /// The page's controller. Left out, as the route leaves it, the page makes
  /// its own from the route's arguments: a posting can open over another
  /// posting's page, through its company or a push, and each shows its own.
  final JobDetailViewController? controller;

  @override
  State<JobDetailView> createState() => _JobDetailViewState();
}

class _JobDetailViewState extends State<JobDetailView> with SignInRefresh {
  late final String _tag = 'job-detail-${identityHashCode(this)}';
  late final JobDetailViewController controller;
  final _scroll = ScrollController();
  final _actionsKey = GlobalKey();
  final _heroKey = GlobalKey();
  final _partKeys = {
    for (final part in JobDetailPart.values) part: GlobalKey(),
  };

  /// The app bar takes over the title once the page's own is gone.
  final _titleShown = ValueNotifier(false);

  // Siri acts on this posting while the page shows it ("bookmark this").
  SiriScreen? _siriScreen;

  JobPosting? _read;
  late JobBrief _brief;

  /// [job] read for its answers, once for each version of it.
  JobBrief _briefOf(JobPosting job) {
    if (!identical(job, _read)) {
      _read = job;
      _brief = JobBrief.of(job);
    }
    return _brief;
  }

  @override
  void initState() {
    super.initState();
    controller =
        widget.controller ?? Get.put(JobDetailViewController(), tag: _tag);
    if (controller.hasJob) {
      _siriScreen = SiriBridgeService.current?.showJobPosting(controller.jobRx);
    }
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    final siriScreen = _siriScreen;
    if (siriScreen != null) SiriBridgeService.current?.hideScreen(siriScreen);
    _scroll.dispose();
    _titleShown.dispose();
    if (widget.controller == null) {
      Get.delete<JobDetailViewController>(tag: _tag);
    }
    super.dispose();
  }

  // The posting came from a guest's list; reload its bookmark for the account.
  @override
  void onSignedIn() => controller.loadJobDetail();

  bool _willShowTitle = false;

  // The hero has moved only once the frame of this scroll is laid out.
  void _onScroll() {
    if (_willShowTitle) return;
    _willShowTitle = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _willShowTitle = false;
      if (mounted) _showTitle();
    });
  }

  void _showTitle() {
    final hero = _heroKey.currentContext;
    final box = hero?.findRenderObject();
    if (hero == null || box is! RenderBox || !box.hasSize) return;
    // The deadline still shows under the title when the bar covers it.
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    _titleShown.value = bottom < MediaQuery.paddingOf(hero).top + 36;
  }

  Future<void> _toggleBookmark() =>
      Get.find<JobViewController>().onBookmarkButtonClick(controller.jobRx);

  /// Brings [part] up under the app bar.
  void _open(JobDetailPart part) {
    final section = _partKeys[part]?.currentContext;
    final box = section?.findRenderObject();
    if (section == null || box is! RenderBox || !_scroll.hasClients) return;
    final position = _scroll.position;
    final offset =
        (RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset -
                MediaQuery.paddingOf(section).top -
                20)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(section)) {
      _scroll.jumpTo(offset);
      return;
    }
    unawaited(
      _scroll.animateTo(
        offset,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.controller == null && !controller.hasJob) {
      // Opened without a posting, the page closes at once.
      return Scaffold(backgroundColor: context.colors.canvas);
    }
    final layout = DuoLayoutData.of(context);
    final media = MediaQuery.of(context);
    final sideWidth = layout.sideBarWidth(media);
    final contentLeft = layout.verticalBarEdge == 'left'
        ? (sideWidth > media.padding.left ? sideWidth : media.padding.left)
        : media.padding.left;
    return DuitDetailScaffold(
      title: ValueListenableBuilder(
        valueListenable: _titleShown,
        builder: (context, shown, title) => AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: title,
        ),
        child: Obx(() => Text(controller.job.title)),
      ),
      actions: Obx(
        () => JobActionsMenu(
          key: _actionsKey,
          job: controller.job,
          onBookmarkTap: _toggleBookmark,
        ),
      ),
      onBack: AppUtils.back,
      extendBodyBehindAppBar: true,
      body: SafeArea(
        top: false,
        bottom: false,
        minimum: EdgeInsets.only(
          left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
          right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
        ),
        // The scaffold gives the app bar's height as the top padding.
        child: Builder(
          builder: (context) {
            final top = MediaQuery.paddingOf(context).top;
            return Obx(
              () => Stack(
                children: [
                  _page(top: top, contentLeft: contentLeft),
                  if (controller.isLoading.value)
                    Positioned(
                      top: top,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(
                        minHeight: 2,
                        color: context.colors.accent,
                        backgroundColor: context.colors.mutedSurface,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: Obx(
        () => JobDetailBottomBar(
          job: controller.job,
          takesWork24: _briefOf(controller.job).application.takesWork24,
          isLoading: controller.isLoading.value,
          hasFailed: controller.loadFailed.value || controller.isGone.value,
          onBookmarkTap: _toggleBookmark,
          onOpenPosting: controller.openPostingUrl,
          question: controller.asksIfApplied.value
              ? AppliedQuestion(onAnswer: controller.answerIfApplied)
              : null,
        ),
      ),
    );
  }

  Widget _page({required double top, required double contentLeft}) {
    final job = controller.job;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            children: [
              CompanyWash(name: job.companyName, height: top + 120),
              Padding(
                padding: EdgeInsets.only(top: top),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (controller.isGone.value)
                      const _Notice(
                        '더 이상 볼 수 없는 공고예요.',
                        action: '돌아가기',
                        onAction: AppUtils.back,
                      )
                    else if (controller.loadFailed.value)
                      _Notice(
                        '최신 공고 정보를 불러오지 못했어요.',
                        action: '다시 시도',
                        onAction: controller.loadJobDetail,
                      ),
                    AdaptiveContent(
                      screenLeft: contentLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _content(job, _briefOf(job)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: JobDetailFooter(sourceType: job.sourceType),
          ),
        ),
      ],
    );
  }

  List<Widget> _content(JobPosting job, JobBrief brief) {
    final isLoading = controller.isLoading.value;
    // Blanks count only in a posting that is all here.
    final isComplete =
        !isLoading && !controller.loadFailed.value && !controller.isGone.value;
    final asks = isComplete && !job.isClosed;
    final parts = _parts(
      job,
      brief,
      toAsk: asks ? brief.toAsk : [],
      inDoubt: asks ? brief.inDoubt : [],
      isComplete: isComplete,
    );
    final image = job.attachFileUrlText;
    return [
      JobDetailHero(
        key: _heroKey,
        job: job,
        closingNote: brief.closingNote,
        company: controller.company,
        onCompanyTap: controller.openCompany,
      ),
      const SizedBox(height: 24),
      if (isComplete || !brief.isBare)
        JobDetailGlance(
          job: job,
          brief: brief,
          parts: parts.keys.toSet(),
          isLoading: isLoading,
          isComplete: isComplete,
          onOpen: _open,
        )
      else if (isLoading)
        JobGlanceGrid.loading(),
      if (JobDetailMedia.isImage(image))
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: JobDetailMedia(imageUrl: image),
          ),
        ),
      for (final MapEntry(key: part, value: section) in parts.entries)
        Padding(
          padding: const EdgeInsets.only(top: 44),
          child: KeyedSubtree(key: _partKeys[part], child: section),
        ),
      const SizedBox(height: 44),
      JobDetailRecord(job: job),
    ];
  }

  /// The parts [job] has something to say in, in reading order.
  Map<JobDetailPart, Widget> _parts(
    JobPosting job,
    JobBrief brief, {
    required List<String> toAsk,
    required List<String> inDoubt,
    required bool isComplete,
  }) {
    final takesCandidacy = isComplete && CandidacyBook.current != null;
    final address = job.mapSearchAddress;
    final places = job.workplaces;
    final phone = job.contactTelnoText;
    final fax = brief.application.takesFax && !(job.chargerFaxNo.contains('--'))
        ? job.chargerFaxNoText
        : null;
    return {
      if (brief.hours case final hours?)
        JobDetailPart.hours: JobDetailHours(hours: hours),
      if (brief.duties case final duties?)
        JobDetailPart.duties: JobDetailDuties(duties: duties),
      if (!brief.requirements.isEmpty)
        JobDetailPart.requirements: JobDetailRequirements(
          requirements: brief.requirements,
        ),
      if (!brief.welfare.isEmpty)
        JobDetailPart.terms: JobDetailTerms(
          welfare: brief.welfare,
          contract: brief.contract,
        ),
      if (places.isNotEmpty)
        JobDetailPart.place: JobDetailPlaces(places: places)
      // A province alone is told in full by its tile.
      else if (address.contains(' '))
        JobDetailPart.place: JobDetailPlace(
          address: address,
          station: brief.station,
          distanceKm: job.distanceKm,
          onOpenMap: controller.openWorkLocationMap,
          onCopy: controller.copyAddress,
        ),
      if (!brief.application.isEmpty ||
          brief.note != null ||
          toAsk.isNotEmpty ||
          inDoubt.isNotEmpty ||
          phone != null ||
          takesCandidacy)
        JobDetailPart.application: JobDetailApplication(
          application: brief.application,
          isClosed: job.isClosed,
          note: brief.note,
          toAsk: toAsk,
          inDoubt: inDoubt,
          isWhole: job.isWhole,
          phone: phone,
          phoneOwner: job.chargerDepartmentText,
          fax: fax,
          onCall: controller.call,
          candidacy: takesCandidacy ? PostingCandidacy(job) : null,
        ),
    };
  }
}

/// Why the page shows only what it was opened with, and what to do about it.
class _Notice extends StatelessWidget {
  const _Notice(this.text, {required this.action, required this.onAction});

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => MaterialBanner(
    content: Text(text),
    backgroundColor: context.colors.subtleSurface,
    actions: [TextButton(onPressed: onAction, child: Text(action))],
  );
}
