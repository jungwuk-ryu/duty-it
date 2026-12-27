import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/volunteer_list_groups.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_list_controls.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_search.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/list_headings.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

/// The volunteer programs under the events tab's header: those that run when
/// the person is free, then those nobody can tell it of.
class VolunteerFeedSliver extends StatelessWidget {
  const VolunteerFeedSliver({
    super.key,
    required this.controller,
    required this.isPullToRefreshing,
  });

  final VolunteerFeedController controller;

  /// A pull to refresh shows its own spinner over the lines it keeps.
  final bool isPullToRefreshing;

  @override
  Widget build(BuildContext context) => Obx(() {
    final free = controller.filter.freeTime;
    final sort = controller.sortingType;
    final paging = controller.pagingState;
    return AdaptivePagedSliver<VolunteerSearchStart?, Rx<VolunteerProgram>>(
      state: paging,
      fetchNextPage: controller.fetchNextPage,
      groupHeaderBuilder: (_, previous, item) => _headerOf(
        item.value,
        previous?.value,
        free,
        sort,
        // One held on a single day may turn up further down.
        hasSure: () => paging.items!.any((item) => _isSure(item.value, free)),
        // The first says whose words the lines lead with.
        aside: previous == null && controller.searchKeyword == null
            ? VolunteerListControls.aiNote
            : null,
      ),
      builderDelegate: PagedChildBuilderDelegate<Rx<VolunteerProgram>>(
        animateTransitions: true,
        transitionDuration: const Duration(milliseconds: 100),
        itemBuilder: (_, programRx, _) => Obx(
          () => VolunteerProgramTile(
            program: programRx.value,
            freeTime: free,
            leadsWithTitle: controller.searchKeyword != null,
            onTap: () => controller.openDetail(programRx),
            onBookmarkTap: () {
              HapticFeedback.mediumImpact();
              controller.onBookmarkButtonClick(programRx);
            },
          ),
        ),
        firstPageProgressIndicatorBuilder: (_) => isPullToRefreshing
            ? const SizedBox.shrink()
            : const VolunteerProgramTilesLoading(),
        newPageProgressIndicatorBuilder: (_) => isPullToRefreshing
            ? const SizedBox.shrink()
            : const Padding(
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
          padding: _Nothing.padding,
          icon: Icons.wifi_off_rounded,
          title: '봉사를 불러오지 못했어요',
          message: '연결을 확인하고 다시 시도해 주세요.',
          actionLabel: '다시 시도',
          onAction: () => controller.fetchNextPage(clearPage: true),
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
  });

  static bool _isSure(VolunteerProgram program, VolunteerFreeTime free) =>
      VolunteerListing.of(program).fit(free) == VolunteerFit.yes;

  static Widget? _headerOf(
    VolunteerProgram program,
    VolunteerProgram? previous,
    VolunteerFreeTime free,
    VolunteerSortingType sort, {
    required bool Function() hasSure,
    String? aside,
  }) {
    if (_isSure(program, free)) {
      final group = VolunteerListGroups.of(program, sort);
      return previous != null &&
              _isSure(previous, free) &&
              VolunteerListGroups.of(previous, sort) == group
          ? null
          : ListGroupHeader(group, aside: aside);
    }
    if (previous != null && !_isSure(previous, free)) return null;
    final asked = VolunteerConditionWords.asked(free);
    return ListGroupHeader(
      hasSure() ? '$asked을 확인해야 하는 봉사' : '$asked이 확인된 봉사는 없어요',
      note: '활동 $asked을 확실히 알 수 없는 봉사예요. 신청 전에 확인해 주세요',
      aside: aside,
    );
  }
}

/// Why the list is empty, and the way out.
class _Nothing extends StatelessWidget {
  const _Nothing(this.controller);

  final VolunteerFeedController controller;

  /// Less above it than elsewhere: with the days on top, the button would end
  /// under the tab bar of a small phone.
  static const padding = EdgeInsets.fromLTRB(32, 28, 32, 48);

  static final _everyKind = VolunteerFilter(
    categories: VolunteerCategory.values.toSet(),
  );

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    if (controller.searchKeyword != null) {
      final isNarrowed = filter != _everyKind;
      return EmptyStateMessage(
        padding: padding,
        icon: Icons.search_off_rounded,
        title: '찾는 봉사가 없어요',
        message: isNarrowed ? '지금 조건 안에서만 찾았어요.' : '기관 이름이나 활동을 짧게 적어 보세요.',
        actionLabel: isNarrowed ? '모든 봉사에서 찾기' : null,
        onAction: () => controller.applyFilter(_everyKind),
      );
    }
    if (filter.freeTime.asksAnything) {
      return EmptyStateMessage(
        padding: padding,
        icon: Icons.event_busy_rounded,
        title: '그때 활동하는 봉사가 없어요',
        message: '다른 날이나 시간으로 바꿔 보세요.',
        actionLabel: '날짜·시간 조건 빼기',
        onAction: () => controller.applyFilter(
          filter.copyWith(freeTime: const VolunteerFreeTime()),
        ),
      );
    }
    if (filter.hasChanges) {
      return EmptyStateMessage(
        padding: padding,
        icon: Icons.search_off_rounded,
        title: '조건에 맞는 봉사가 없어요',
        message: '지역이나 분야를 넓혀 보세요.',
        actionLabel: '조건 모두 지우기',
        onAction: controller.resetFilter,
      );
    }
    return const EmptyStateMessage(
      padding: padding,
      icon: Icons.volunteer_activism_outlined,
      title: '지금 모집 중인 봉사가 없어요',
      message: '새 봉사가 올라오면 여기에 보여드릴게요.',
    );
  });
}

/// What the list says once it is through: that there is a kind it leaves out
/// until asked for.
class _EndNote extends StatelessWidget {
  const _EndNote(this.controller);

  final VolunteerFeedController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final filter = controller.filter;
    if (filter.categories.isNotEmpty) return const SizedBox(height: 28);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ListingTile.inset,
        20,
        ListingTile.inset,
        8,
      ),
      child: Column(
        children: [
          Text(
            AppUtils.keepWords('요양원이나 장애인 시설에서 하는 돌봄 봉사도 있어요.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
          ),
          TextButton(
            onPressed: () => controller.applyFilter(
              filter.togglingCategory(VolunteerCategory.care),
            ),
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              minimumSize: const Size(48, 44),
            ),
            child: const Text(
              '돌봄 봉사도 보기',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  });
}
