import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:duty_it/app/modules/company/controllers/company_detail_controller.dart';
import 'package:duty_it/app/modules/company/widgets/company_avatar.dart';
import 'package:duty_it/app/modules/company/widgets/company_buttons.dart';
import 'package:duty_it/app/modules/company/widgets/company_empty_state.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/job_posting_tile.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

/// A company's own page: who it is under a wash of its color, its bookmark
/// and new-posting alert side by side, a few numbers, what it does, and the
/// postings it has open.
class CompanyDetailView extends StatefulWidget {
  const CompanyDetailView({super.key, required this.company});

  /// What the screen that opened it knew of the company, shown at once.
  final Company company;

  static String routeOf(int companyId) => '/companies/$companyId';

  /// Opens [company]'s page, unless it is the page already in front.
  static Future<void>? open(Company company) {
    final route = routeOf(company.id);
    if (Get.currentRoute == route) return null;
    return Get.to<void>(
      () => CompanyDetailView(company: company),
      routeName: route,
      preventDuplicates: false,
    );
  }

  @override
  State<CompanyDetailView> createState() => _CompanyDetailViewState();
}

class _CompanyDetailViewState extends State<CompanyDetailView>
    with SignInRefresh {
  // A posting can lead to another company's page, so each page has its own.
  late final String _tag = 'company-${identityHashCode(this)}';
  late final CompanyDetailController controller = Get.put(
    CompanyDetailController(widget.company),
    tag: _tag,
  );
  final _scroll = ScrollController();
  final _titleShown = ValueNotifier(false);

  static const _titleAfter = 150.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final shown = _scroll.hasClients && _scroll.offset > _titleAfter;
      if (shown != _titleShown.value) _titleShown.value = shown;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _titleShown.dispose();
    Get.delete<CompanyDetailController>(tag: _tag);
    super.dispose();
  }

  // The page came from a guest's list; load the account's bookmark and alert.
  @override
  void onSignedIn() => unawaited(controller.load());

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: ValueListenableBuilder<bool>(
        valueListenable: _titleShown,
        builder: (_, shown, child) => AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: child,
        ),
        child: Obx(() => Text(controller.company.value.name)),
      ),
      onBack: Get.back,
      extendBodyBehindAppBar: true,
      body: DisplayFeatureSubScreen(
        child: SafeArea(
          top: false,
          bottom: false,
          minimum: EdgeInsets.only(
            left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
            right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
          ),
          child: AdaptiveContent(
            maxWidth: 720,
            avoidFold: false,
            child: Builder(
              // Below the Scaffold, the top padding includes the bar.
              builder: (context) => _body(MediaQuery.paddingOf(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(EdgeInsets inset) => Obx(() {
    if (controller.hasLoadError.value) {
      return Center(
        child: CompanyEmptyState(
          icon: Icons.apartment_rounded,
          title: '회사 정보를 불러오지 못했어요',
          message: '연결 상태를 확인하고 다시 시도해 주세요.',
          actionLabel: '다시 시도',
          onAction: () => unawaited(controller.load()),
        ),
      );
    }
    final company = controller.company.value;
    return RefreshIndicator.adaptive(
      edgeOffset: inset.top,
      onRefresh: controller.load,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _Hero(company: company, top: inset.top),
          ),
          SliverToBoxAdapter(child: _Actions(controller: controller)),
          SliverToBoxAdapter(child: _Stats(company: company)),
          SliverToBoxAdapter(
            child: _About(
              company: company,
              loading: controller.isLoading.value,
              onOpenMap: controller.openMap,
              onOpenHomepage: controller.openHomepage,
            ),
          ),
          SliverToBoxAdapter(
            child: _SectionTitle(
              '채용 중인 공고',
              trailing: company.activeJobPostingCount,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: PagedSliverList<String?, Rx<JobPosting>>(
              state: controller.jobs,
              fetchNextPage: controller.fetchNextJobs,
              builderDelegate: PagedChildBuilderDelegate<Rx<JobPosting>>(
                animateTransitions: true,
                itemBuilder: (_, jobRx, _) => _JobTile(
                  key: ValueKey(jobRx.value.id),
                  jobRx: jobRx,
                  companyId: company.id,
                ),
                firstPageProgressIndicatorBuilder: (_) => const _JobsLoading(),
                newPageProgressIndicatorBuilder: (_) => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator.adaptive(),
                    ),
                  ),
                ),
                noItemsFoundIndicatorBuilder: (_) => Obx(() {
                  final alert = controller.service.hasAlert(company.id);
                  return CompanyEmptyState(
                    icon: Icons.work_outline_rounded,
                    title: '지금은 채용 중인 공고가 없어요',
                    message: alert
                        ? '새 공고가 올라오면 바로 알려드릴게요.'
                        : '새 공고 알림을 켜 두면 올라오는 대로 알려드려요.',
                    actionLabel: alert ? null : '새 공고 알림 받기',
                    onAction: alert
                        ? null
                        : () => unawaited(controller.toggleAlert()),
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                  );
                }),
                firstPageErrorIndicatorBuilder: (_) => CompanyEmptyState(
                  icon: Icons.wifi_off_rounded,
                  title: '공고를 불러오지 못했어요',
                  message: '연결 상태를 확인하고 다시 시도해 주세요.',
                  actionLabel: '다시 시도',
                  onAction: () => unawaited(controller.retryJobs()),
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                ),
                newPageErrorIndicatorBuilder: (_) => Center(
                  child: TextButton(
                    onPressed: () => unawaited(controller.retryJobs()),
                    child: const Text('더 불러오기'),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: inset.bottom + 32)),
        ],
      ),
    );
  });
}

/// The company's mark and name over a wash of its color that fades into the
/// page, as a profile's cover does.
class _Hero extends StatelessWidget {
  const _Hero({required this.company, required this.top});

  final Company company;
  final double top;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = CompanyAvatar.colorsOf(company.name, dark: dark).background;
    final region = CompanyText.region(company);
    final employees = CompanyText.employees(company);
    final chips = [
      if (region != null) (Icons.place_outlined, region),
      if (company.size.isNotEmpty) (Icons.domain_rounded, company.size),
      if (employees != null) (Icons.groups_outlined, employees),
    ];
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: top + 110,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [tint, tint.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + 28, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: colors.canvas, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .35 : .08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: CompanyAvatar(name: company.name, size: 76),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  company.name.isEmpty ? '회사명 없음' : company.name,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    height: 1.3,
                  ),
                ),
              ),
              if (company.industry.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  company.industry,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (icon, text) in chips)
                      _FactChip(icon: icon, text: text),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.icon),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// The bookmark and the new-posting alert, which are separate: a company can
/// be saved without alerts, or followed without being saved.
class _Actions extends StatelessWidget {
  const _Actions({required this.controller});

  final CompanyDetailController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Obx(() {
        final service = controller.service;
        final company = controller.company.value;
        final saved = service.isBookmarked(company);
        final alert = service.hasAlert(company.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: CompanyActionButton(
                    on: saved,
                    busy: false,
                    icon: Icons.bookmark_border_rounded,
                    onIcon: Icons.bookmark_rounded,
                    label: '북마크',
                    onLabel: '북마크함',
                    onTap: () => unawaited(controller.toggleBookmark()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CompanyActionButton(
                    on: alert,
                    busy: service.isAlertBusy(company.id),
                    icon: Icons.notifications_none_rounded,
                    onIcon: Icons.notifications_active_rounded,
                    label: '새 공고 알림',
                    onLabel: '알림 받는 중',
                    strong: true,
                    onTap: () => unawaited(controller.toggleAlert()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                AppUtils.keepWords(
                  alert
                      ? '새 공고가 올라오면 알려드려요. 밤 9시부터 아침 8시 사이 공고는 아침에 모아서 보내요.'
                      : '알림을 켜면 이 회사에 새 공고가 올라올 때 바로 알려드려요.',
                ),
                key: ValueKey(alert),
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// A few numbers about the company, side by side.
class _Stats extends StatelessWidget {
  const _Stats({required this.company});

  final Company company;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final third = company.employeeCount != null
        ? ('직원', CompanyText.count(company.employeeCount!), '명')
        : null;
    final stats = [
      ('채용 중', _count(company.activeJobPostingCount), '건'),
      ('북마크', _count(company.bookmarkCount), '명'),
      ?third,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: colors.subtleSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border.withValues(alpha: .6)),
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              for (final (index, (label, value, unit)) in stats.indexed) ...[
                if (index > 0)
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    indent: 6,
                    endIndent: 6,
                    color: colors.border,
                  ),
                Expanded(
                  child: _Stat(label: label, value: value, unit: unit),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String? _count(int? value) =>
      value == null ? null : CompanyText.count(value);
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.unit});

  final String label;
  final String? value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: value == null ? '$label 정보 없음' : '$label $value$unit',
      excludeSemantics: true,
      child: Column(
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value ?? '–',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (value != null)
                  TextSpan(
                    text: unit,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.3),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});

  final String title;
  final int? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 12),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(
                color: colors.text,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -.3,
                height: 1.35,
              ),
            ),
            if (trailing case final count? when count > 0) ...[
              const SizedBox(width: 6),
              Text(
                CompanyText.count(count),
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What the company does and the facts about it that people look for.
class _About extends StatelessWidget {
  const _About({
    required this.company,
    required this.loading,
    required this.onOpenMap,
    required this.onOpenHomepage,
  });

  final Company company;
  final bool loading;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenHomepage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final homepage = CompanyText.homepage(company);
    final rows = <Widget>[
      if (company.representative.isNotEmpty)
        _InfoRow(label: '대표자', value: company.representative),
      if (company.industry.isNotEmpty)
        _InfoRow(label: '업종', value: company.industry),
      if (company.size.isNotEmpty)
        _InfoRow(label: '기업 규모', value: company.size),
      if (CompanyText.employees(company) != null)
        _InfoRow(
          label: '직원 수',
          value: '${CompanyText.count(company.employeeCount!)}명',
        ),
      if (CompanyText.address(company) case final address
          when address.isNotEmpty)
        _InfoRow(
          label: '주소',
          value: address,
          action: '지도',
          onTap: onOpenMap,
        ),
      if (homepage != null)
        _InfoRow(
          label: '홈페이지',
          value: CompanyText.homepageLabel(homepage),
          link: true,
          onTap: onOpenHomepage,
          onLongPress: () {
            unawaited(Clipboard.setData(ClipboardData(text: '$homepage')));
            AppUtils.showSnackBar('홈페이지 주소를 복사했어요.');
          },
        ),
    ];
    final empty = rows.isEmpty && company.business.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('회사 소개'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: empty && loading
                ? const _AboutLoading()
                : empty
                ? Text(
                    '등록된 회사 정보가 아직 없어요.',
                    style: TextStyle(color: colors.muted, fontSize: 14),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (company.business.isNotEmpty) ...[
                        _ExpandableText(company.business),
                        if (rows.isNotEmpty) const SizedBox(height: 14),
                      ],
                      ...rows,
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.action,
    this.link = false,
    this.onTap,
    this.onLongPress,
  });

  final String label;
  final String value;
  final String? action;
  final bool link;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: link ? colors.link : colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.5,
                decoration: link ? TextDecoration.underline : null,
                decorationColor: colors.link.withValues(alpha: .5),
              ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 8),
            Text(
              action!,
              style: TextStyle(
                color: colors.link,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                height: 1.6,
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(8),
        child: row,
      ),
    );
  }
}

/// A long description, three lines until asked for the rest.
class _ExpandableText extends StatefulWidget {
  const _ExpandableText(this.text);

  final String text;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _expanded = false;

  static const _lines = 3;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(color: colors.text, fontSize: 15, height: 1.65);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _expanded ? null : _lines,
              overflow: _expanded ? null : TextOverflow.ellipsis,
            ),
            if (overflows)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: colors.secondaryText,
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(_expanded ? '접기' : '더 보기'),
              ),
          ],
        );
      },
    );
  }
}

class _JobTile extends StatelessWidget {
  const _JobTile({super.key, required this.jobRx, required this.companyId});

  final Rx<JobPosting> jobRx;
  final int companyId;

  @override
  Widget build(BuildContext context) => Obx(
    () => JobPostingTile(
      job: jobRx.value,
      // The posting's page leads back here rather than to a second copy.
      onTap: () => Get.toNamed(
        Routes.JOB_DETAIL,
        arguments: {'jobRx': jobRx, 'companyContext': companyId},
      ),
      onBookmarkTap: () {
        HapticFeedback.mediumImpact();
        if (Get.isRegistered<JobViewController>()) {
          unawaited(Get.find<JobViewController>().onBookmarkButtonClick(jobRx));
        }
      },
    ),
  );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.height, this.width, this.radius = 8});

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class _AboutLoading extends StatelessWidget {
  const _AboutLoading();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Skeleton(height: 14),
      SizedBox(height: 10),
      _Skeleton(height: 14),
      SizedBox(height: 10),
      _Skeleton(height: 14, width: 180),
    ],
  );
}

class _JobsLoading extends StatelessWidget {
  const _JobsLoading();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      _Skeleton(height: 128, radius: 11),
      SizedBox(height: 12),
      _Skeleton(height: 128, radius: 11),
    ],
  );
}
