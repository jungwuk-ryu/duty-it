import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

/// The volunteer cards under the events tab's header.
class VolunteerFeedSliver extends StatelessWidget {
  const VolunteerFeedSliver({
    super.key,
    required this.controller,
    required this.isPullToRefreshing,
  });

  final VolunteerFeedController controller;

  /// A pull to refresh shows its own spinner over the cards it keeps.
  final bool isPullToRefreshing;

  @override
  Widget build(BuildContext context) => Obx(
    () => AdaptivePagedSliver<String?, Rx<VolunteerProgram>>(
      state: controller.pagingState,
      fetchNextPage: controller.fetchNextPage,
      builderDelegate: PagedChildBuilderDelegate<Rx<VolunteerProgram>>(
        animateTransitions: true,
        transitionDuration: const Duration(milliseconds: 100),
        itemBuilder: (_, programRx, _) => Obx(
          () => VolunteerProgramTile(
            program: programRx.value,
            onTap: () => controller.openDetail(programRx),
            onBookmarkTap: () {
              HapticFeedback.mediumImpact();
              controller.onBookmarkButtonClick(programRx);
            },
          ),
        ),
        firstPageProgressIndicatorBuilder: (_) => isPullToRefreshing
            ? const SizedBox.shrink()
            : const Center(child: CircularProgressIndicator.adaptive()),
        newPageProgressIndicatorBuilder: (_) => isPullToRefreshing
            ? const SizedBox.shrink()
            : const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator.adaptive(),
                ),
              ),
        noItemsFoundIndicatorBuilder: (_) => NoSearchItemIndicator(
          text: controller.searchKeyword != null
              ? '검색 결과가 존재하지 않습니다.'
              : controller.hasFilterChanges
              ? '조건에 맞는 봉사가 없어요.\n필터를 넓혀 보세요.'
              : '지금 모집 중인 봉사가 없어요.\n새 봉사가 올라오면 이곳에 보여 드릴게요.',
        ),
        firstPageErrorIndicatorBuilder: (_) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: AppNormalButton(
              text: '재시도',
              onTap: () => controller.fetchNextPage(clearPage: true),
            ),
          ),
        ),
        newPageErrorIndicatorBuilder: (_) => Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: AppNormalButton(
                text: '재시도',
                onTap: () => controller.fetchNextPage(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
