import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_list_groups.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/modules/job/widgets/job_app_bar.dart';
import 'package:duty_it/app/modules/job/widgets/job_card.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_list_controls.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_list_top.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_empty_indicator.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/job_posting_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class JobView extends GetView<JobViewController> {
  const JobView({super.key});

  static const double _refreshIndicatorAreaHeight = 48;
  static const double _iosRefreshTriggerPullDistance = 64;
  static const double _iosRefreshIndicatorExtent = 44;

  NewNurseJobsController get _recruitments =>
      Get.find<NewNurseJobsController>();

  Future<void> _refresh() => Future.wait([
    controller.onPullToRefresh(),
    if (controller.showsRecruitments) _recruitments.load(),
  ]);

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final useCupertinoRefreshControl =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

    final scrollView = CustomScrollView(
      physics: useCupertinoRefreshControl
          ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
          : const AlwaysScrollableScrollPhysics(),
      controller: controller.scrollController,
      slivers: [
        const DuitTopAppBarSliver(child: JobAppBar()),
        // Right under the bar: a pull stretches only what comes before the
        // page's own content.
        if (useCupertinoRefreshControl)
          CupertinoSliverRefreshControl(
            refreshTriggerPullDistance: _iosRefreshTriggerPullDistance,
            refreshIndicatorExtent: _iosRefreshIndicatorExtent,
            onRefresh: _refresh,
          )
        else
          SliverToBoxAdapter(child: _PullIndicator(controller: controller)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                JobListTop(controller: controller, recruitments: _recruitments),
                FoldSafeHeader(child: JobListControls(controller: controller)),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(
            horizontal: 16 - JobPostingTile.inset,
          ),
          sliver: Obx(() {
            final sort = controller.sortingType;
            // An order shown only until the place is known has no groups.
            return AdaptivePagedSliver<String?, Rx<JobPosting>>(
              state: controller.pagingState,
              fetchNextPage: controller.fetchNextPage,
              groupHeaderBuilder: (_, previous, item) {
                final group = JobListGroups.of(item.value, sort);
                final isSame =
                    previous != null &&
                    JobListGroups.of(previous.value, sort) == group;
                return group == null || isSame ? null : _GroupHeader(group);
              },
              builderDelegate: PagedChildBuilderDelegate<Rx<JobPosting>>(
                animateTransitions: true,
                transitionDuration: const Duration(milliseconds: 100),
                itemBuilder: (_, item, _) => JobCard(
                  jobRx: item,
                  onTap: () => controller.openJobDetail(item),
                ),
                firstPageProgressIndicatorBuilder: (_) =>
                    const JobPostingTilesLoading(),
                newPageProgressIndicatorBuilder: (_) => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator.adaptive(),
                    ),
                  ),
                ),
                noItemsFoundIndicatorBuilder: (_) => _Nothing(controller),
                noMoreItemsIndicatorBuilder: (_) => _EndNote(controller),
                firstPageErrorIndicatorBuilder: (_) => EmptyStateMessage(
                  icon: Icons.wifi_off_rounded,
                  title: '공고를 불러오지 못했어요',
                  message: '연결을 확인하고 다시 시도해 주세요.',
                  actionLabel: '다시 시도',
                  onAction: () {
                    controller.fetchNextPage(clearPage: true);
                    if (_recruitments.hasFailed) _recruitments.load();
                  },
                ),
                newPageErrorIndicatorBuilder: (_) => Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: TextButton.icon(
                      onPressed: controller.fetchNextPage,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('이어서 불러오기'),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );

    return useCupertinoRefreshControl
        ? scrollView
        : RefreshIndicator.noSpinner(
            onStatusChange: controller.updateRefreshIndicatorStatus,
            onRefresh: _refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: controller.onPullToRefreshScrollNotification,
              child: scrollView,
            ),
          );
  }
}

/// The room a pull opens on Android, and how far it has to go.
class _PullIndicator extends StatelessWidget {
  const _PullIndicator({required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final showIndicator = controller.shouldShowRefreshIndicator;
    final isRefreshing = controller.isPullToRefreshing;
    final progress = controller.pullToRefreshProgress;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: showIndicator ? JobView._refreshIndicatorAreaHeight : 0,
      alignment: Alignment.center,
      child: showIndicator
          ? SizedBox.square(
              dimension: 20,
              child: isRefreshing
                  ? const CircularProgressIndicator.adaptive()
                  : CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 2.5,
                    ),
            )
          : null,
    );
  });
}

/// The days the postings below came in, or how soon they close.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        JobPostingTile.inset,
        20,
        JobPostingTile.inset,
        2,
      ),
      child: Text(
        label,
        style: TextStyle(
          color: context.colors.secondaryText,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
      ),
    ),
  );
}

/// Why the list is empty, and the way out.
class _Nothing extends StatelessWidget {
  const _Nothing(this.controller);

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final isSearch = controller.searchQuery.isNotEmpty;
    if (controller.selectedTab == JobTab.bookmark &&
        !isSearch &&
        !controller.hasFilterChanges) {
      return const NoBookmarkedItemIndicator(
        text: '북마크된 채용공고가 없습니다.\n채용 리스트에서 북마크를 추가해보세요.',
      );
    }
    // Nothing near enough says how to reach further.
    if (controller.showsNearby) {
      return NearbyEmptyIndicator(controller: controller);
    }
    final filter = controller.filter;
    if (filter.shifts.isNotEmpty) {
      return EmptyStateMessage(
        icon: Icons.schedule_rounded,
        title: '고른 근무만 하는 공고가 없어요',
        message: '근무 시간을 알 수 없는 공고는 빠져 있어요.',
        actionLabel: '모든 근무 보기',
        onAction: () =>
            controller.applyFilter(filter.copyWith(shifts: const {})),
      );
    }
    if (isSearch) {
      return EmptyStateMessage(
        icon: Icons.search_off_rounded,
        title: '찾는 공고가 없어요',
        message: controller.hasFilterChanges
            ? '지금 조건 안에서만 찾았어요.'
            : '병원 이름이나 부서를 짧게 적어 보세요.',
        actionLabel: controller.hasFilterChanges ? '전체 공고에서 찾기' : null,
        onAction: controller.showEverything,
      );
    }
    if (!controller.hasFilterChanges) return const NoSearchItemIndicator();
    return EmptyStateMessage(
      icon: Icons.search_off_rounded,
      title: '조건에 맞는 공고가 없어요',
      message: '지역이나 기관을 넓히면 더 볼 수 있어요.',
      actionLabel: '전체 공고 보기',
      onAction: controller.showEverything,
    );
  });
}

/// A list kept to some shifts has left out postings that do not tell theirs,
/// which only its end can say without being in the way.
class _EndNote extends StatelessWidget {
  const _EndNote(this.controller);

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(
    () => controller.filter.shifts.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              JobPostingTile.inset,
              20,
              JobPostingTile.inset,
              8,
            ),
            child: Text(
              '근무 시간을 알 수 있는 공고만 보여드렸어요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
  );
}
