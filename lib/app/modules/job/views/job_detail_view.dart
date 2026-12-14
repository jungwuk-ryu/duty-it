import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/company/widgets/company_link_card.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_bottom_bar.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_chip_wrap.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_footer.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_info_row.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_media.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_summary_card.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_tab_bar.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_actions_menu.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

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
  final ScrollController _scrollController = ScrollController();
  final List<GlobalKey> _sectionKeys = List.generate(4, (_) => GlobalKey());
  int _selectedTabIndex = 0;
  final _actionsKey = GlobalKey();

  // Siri acts on this posting while the page shows it ("bookmark this").
  SiriScreen? _siriScreen;

  @override
  void initState() {
    super.initState();
    controller =
        widget.controller ??
        Get.put(JobDetailViewController(), tag: _tag);
    if (controller.hasJob) {
      _siriScreen = SiriBridgeService.current?.showJobPosting(controller.jobRx);
    }
  }

  @override
  void dispose() {
    final siriScreen = _siriScreen;
    if (siriScreen != null) SiriBridgeService.current?.hideScreen(siriScreen);
    _scrollController.dispose();
    if (widget.controller == null) {
      Get.delete<JobDetailViewController>(tag: _tag);
    }
    super.dispose();
  }

  // The posting came from a guest's list; reload its bookmark for the account.
  @override
  void onSignedIn() => controller.loadJobDetail();

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final media = MediaQuery.of(context);
    final sideWidth = layout.sideBarWidth(media);
    final contentLeft = layout.verticalBarEdge == 'left'
        ? (sideWidth > media.padding.left ? sideWidth : media.padding.left)
        : media.padding.left;
    return DuitDetailScaffold(
      title: Obx(() => Text(controller.job.title)),
      actions: Obx(
        () => JobActionsMenu(
          key: _actionsKey,
          job: controller.job,
          onBookmarkTap: () => Get.find<JobViewController>()
              .onBookmarkButtonClick(controller.jobRx),
        ),
      ),
      onBack: Get.back,
      extendBodyBehindAppBar: true,
      body: SafeArea(
        top: false,
        bottom: false,
        minimum: EdgeInsets.only(
          left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
          right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
        ),
        child: AdaptiveContent(
          screenLeft: contentLeft,
          child: Obx(() {
            final job = controller.job;

            return Stack(
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: _handleScrollNotification,
                  child: CustomScrollView(
                    controller: _scrollController,
                    slivers: [
                      const _AppBarInset(),
                      SliverToBoxAdapter(
                        child: _HeaderContent(
                          job: job,
                          company: controller.company,
                          onCompanyTap: controller.openCompany,
                        ),
                      ),
                      JobDetailTabHeader(
                        selectedIndex: _selectedTabIndex,
                        onTap: _scrollToSection,
                      ),
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            JobDetailMedia(imageUrl: job.attachFileUrlText),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _section(0, _buildRecruitmentSection(job)),
                                  _section(1, _buildWorkConditionSection(job)),
                                  _section(2, _buildPreferenceSection(job)),
                                  _section(3, _buildWelfareSection(job)),
                                  _buildEtcSection(job),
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
                  ),
                ),
                if (controller.isLoading.value)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    // Sit below the app bar the content scrolls under.
                    child: Builder(
                      builder: (context) => Padding(
                        padding: EdgeInsets.only(
                          top: MediaQuery.paddingOf(context).top,
                        ),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: context.colors.accent,
                          backgroundColor: context.colors.mutedSurface,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ),
      ),
      bottomNavigationBar: Obx(
        () => JobDetailBottomBar(
          jobRx: controller.jobRx,
          onApplyTap: controller.openPostingUrl,
          isApplyEnabled: controller.job.externalPostingUri != null,
        ),
      ),
    );
  }

  void _scrollToSection(int index) {
    setState(() => _selectedTabIndex = index);
    final context = _sectionKeys[index].currentContext;
    final section = context?.findRenderObject();
    if (context == null ||
        section is! RenderBox ||
        !_scrollController.hasClients) {
      return;
    }

    // Lands the section's title clear of the app bar, the pinned tabs and
    // the fade below them.
    final landing =
        MediaQuery.paddingOf(context).top +
        JobDetailTabHeaderDelegate.coveredExtent +
        8;
    final viewport = RenderAbstractViewport.of(section);
    final top = section.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final position = _scrollController.position;
    _scrollController.animateTo(
      (position.pixels + top - landing).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth == 0) {
      _syncSelectedTabWithScroll();
    }
    return false;
  }

  void _syncSelectedTabWithScroll() {
    var nextIndex = _selectedTabIndex;
    for (var i = 0; i < _sectionKeys.length; i++) {
      final context = _sectionKeys[i].currentContext;
      if (context == null) continue;

      final renderObject = context.findRenderObject();
      if (renderObject is! RenderBox) continue;

      final top = renderObject.localToGlobal(Offset.zero).dy;
      if (top <= 360) nextIndex = i;
    }

    if (nextIndex != _selectedTabIndex && mounted) {
      setState(() => _selectedTabIndex = nextIndex);
    }
  }

  Widget _section(int index, Widget child) {
    return KeyedSubtree(key: _sectionKeys[index], child: child);
  }

  JobDetailSection _buildRecruitmentSection(JobPosting job) {
    return JobDetailSection(
      title: '모집요강',
      rows: <JobDetailInfoRowData?>[
        _row('모집 인원', job.recruitmentCountText),
        _row('모집 직종', job.jobCategoryText),
        _optionalRow('직종 키워드', job.keywordText),
        _row('경력', job.careerText),
        _optionalRow('자격 면허', job.certificateText),
        _optionalRow('관련 직종', job.relatedJobText),
        _row('학력', job.educationText),
        _optionalRow('전형방법', job.selectionMethodText),
        _optionalRow('접수방법', job.receiptMethodText),
        _optionalRow('제출서류', job.submitDocumentText),
        _optionalRow('직무내용', job.jobContentText),
      ].whereType<JobDetailInfoRowData>().toList(),
    );
  }

  JobDetailSection _buildWorkConditionSection(JobPosting job) {
    return JobDetailSection(
      title: '근무조건',
      rows: [
        _row('고용 형태', job.employmentTypeText),
        _row('근무 시간', job.workTimeText),
        _row('사회 보험', job.fourInsText),
        _row('임금 조건', job.salaryText),
        _row('근무 형태', job.workTypeText),
        _row('퇴직 급여', job.retirePayText),
        _row(
          '근무 예정지',
          job.locationText,
          onTap: job.mapSearchAddress.isEmpty
              ? null
              : controller.openWorkLocationMap,
        ),
      ],
      children: [
        if (_optionalRow('인근 전철역', job.nearLineText) case final row?)
          JobDetailInfoRow(row: row),
        if (_optionalRow('채용 담당 부서', job.chargerDepartmentText) case final row?)
          JobDetailInfoRow(row: row),
        if (_optionalRow('문의 전화', job.contactTelnoText) case final row?)
          JobDetailInfoRow(row: row),
      ],
    );
  }

  JobDetailSection _buildPreferenceSection(JobPosting job) {
    return JobDetailSection(
      title: '우대사항',
      rows: [
        _row('전공', job.majorText),
        _row('컴퓨터 활용 능력', job.computerAbilityText),
        _row('외국어 능력', job.foreignLanguageText),
        _row('우대조건', job.preferredConditionText),
        _row('기타 우대사항', job.etcPreferredConditionText),
      ],
    );
  }

  JobDetailSection _buildWelfareSection(JobPosting job) {
    return JobDetailSection(
      title: '복리후생',
      rows: const [],
      children: [
        if (job.welfareTags.isNotEmpty) _chipInfoRow('복리후생', job.welfareTags),
        if (_optionalRow('기타 복리후생', job.etcWelfareText) case final row?)
          JobDetailInfoRow(row: row),
        if (_optionalRow('장애인 편의시설', job.disabilityConvenienceText)
            case final row?)
          JobDetailInfoRow(row: row),
      ],
    );
  }

  JobDetailSection _buildEtcSection(JobPosting job) {
    return JobDetailSection(
      title: '기타사항',
      rows: [
        _row('병역 특례 복무자 채용', job.militaryServiceText),
        _row('그 밖의 희망사항', job.etcHopeText),
        if (job.showsWantedAuthNo) _row('구인인증번호', job.wantedAuthNoText),
        _row('등록일', job.postedAtText),
        _row('마감일', job.expiresAtText, valueColor: context.colors.accent),
        _row('정보 출처', job.sourceText),
      ],
    );
  }

  JobDetailInfoRowData _row(
    String label,
    String? value, {
    Color? valueColor,
    VoidCallback? onTap,
  }) {
    return JobDetailInfoRowData(
      label: label,
      value: value == null || value.isEmpty ? '-' : value,
      valueColor: valueColor,
      onTap: onTap,
    );
  }

  JobDetailInfoRowData? _optionalRow(
    String label,
    String? value, {
    Color? valueColor,
    VoidCallback? onTap,
  }) {
    if (value == null || value.isEmpty) return null;
    return JobDetailInfoRowData(
      label: label,
      value: value,
      valueColor: valueColor,
      onTap: onTap,
    );
  }

  Widget _chipInfoRow(String label, List<String> chips) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 14,
                fontWeight: FontWeight.w400,
                height: 1.60,
              ),
            ),
          ),
          Expanded(child: JobDetailChipWrap(chips: chips)),
        ],
      ),
    );
  }
}

/// Reserves the app bar's height and stays pinned, so content scrolls under
/// the bar while the tab bar pins just below it.
class _AppBarInset extends StatelessWidget {
  const _AppBarInset();

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
    pinned: true,
    delegate: _AppBarInsetDelegate(MediaQuery.paddingOf(context).top),
  );
}

class _AppBarInsetDelegate extends SliverPersistentHeaderDelegate {
  const _AppBarInsetDelegate(this.extent);

  final double extent;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => const SizedBox.expand(); // A header's paint extent is its child's size.

  @override
  bool shouldRebuild(_AppBarInsetDelegate oldDelegate) =>
      extent != oldDelegate.extent;
}

class _HeaderContent extends StatelessWidget {
  final JobPosting job;
  final Company? company;
  final VoidCallback onCompanyTap;

  const _HeaderContent({
    required this.job,
    required this.company,
    required this.onCompanyTap,
  });

  @override
  Widget build(BuildContext context) {
    final companyName = job.companyName.trim();
    final title = job.title.trim();

    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              companyName.isEmpty ? '-' : companyName,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.20,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              title.isEmpty ? '-' : title,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 1.20,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              job.closeLabel,
              style: TextStyle(
                color: context.colors.accent,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                height: 1.60,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: JobDetailSummaryCard(job: job),
          ),
          if (company case final company?) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: CompanyLinkCard(company: company, onTap: onCompanyTap),
            ),
          ],
        ],
      ),
    );
  }
}
