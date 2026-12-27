import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/cupertino.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/event_card.dart';
import 'package:duty_it/app/modules/home/widgets/events_first_page_error_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/home/widgets/home_header.dart';
import 'package:duty_it/app/modules/home/widgets/event_subscription_prompt.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_feed_sliver.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_header.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/event_subscription_prompt_service.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/list_page_intro.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class HomeView extends GetView<HomeViewController> {
  const HomeView({super.key});

  static const double _margin = 16;
  static const double _refreshIndicatorAreaHeight = 48;
  static const double _iosRefreshTriggerPullDistance = 64;
  static const double _iosRefreshIndicatorExtent = 44;

  /// The volunteer list's groups come with room above them.
  static double _listTopSpacing(HomeFeed feed) =>
      feed == HomeFeed.volunteer ? 0 : 16;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final useCupertinoRefreshControl =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

    final scrollView = Obx(() {
      final feed = controller.feed;
      return CustomScrollView(
        physics: useCupertinoRefreshControl
            ? const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              )
            : const AlwaysScrollableScrollPhysics(),
        controller: controller.scrollController,
        slivers: [
          const DuitTopAppBarSliver(child: HomeAppBar()),

          // Right under the bar: a pull reaches it only while nothing of the
          // page's own content comes before it.
          if (useCupertinoRefreshControl)
            CupertinoSliverRefreshControl(
              refreshTriggerPullDistance: _iosRefreshTriggerPullDistance,
              refreshIndicatorExtent: _iosRefreshIndicatorExtent,
              onRefresh: controller.onPullToRefresh,
            ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FoldSafeHeader(
                child: ListPageIntro.tabs(
                  tabs: [for (final feed in HomeFeed.values) feed.title],
                  selectedTab: feed.index,
                  onTabSelected: (index) =>
                      controller.feed = HomeFeed.values[index],
                ),
              ),
            ),
          ),

          // Each feed's header and list start afresh when the feed changes.
          SliverToBoxAdapter(
            key: ValueKey((#header, feed)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _margin),
              child: FoldSafeHeader(
                child: switch (feed) {
                  HomeFeed.event => HomeHeader(controller: controller),
                  HomeFeed.volunteer => VolunteerHeader(
                    controller: Get.find<VolunteerFeedController>(),
                    margin: _margin,
                  ),
                },
              ),
            ),
          ),

          if (useCupertinoRefreshControl)
            SliverToBoxAdapter(child: SizedBox(height: _listTopSpacing(feed)))
          else
            Obx(() {
              final showIndicator = controller.shouldShowRefreshIndicator;
              final isRefreshing = controller.isPullToRefreshing;
              final progress = controller.pullToRefreshProgress;

              return SliverToBoxAdapter(
                child: AnimatedContainer(
                  duration: Duration(milliseconds: 120),
                  height: showIndicator
                      ? _refreshIndicatorAreaHeight
                      : _listTopSpacing(feed),
                  alignment: Alignment.topCenter,
                  child: showIndicator
                      ? Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: isRefreshing
                                ? CircularProgressIndicator.adaptive()
                                : CircularProgressIndicator(
                                    value: progress,
                                    strokeWidth: 2.5,
                                  ),
                          ),
                        )
                      : null,
                ),
              );
            }),

          SliverPadding(
            key: ValueKey((#list, feed)),
            padding: EdgeInsets.symmetric(
              horizontal: feed == HomeFeed.volunteer
                  ? _margin - ListingTile.inset
                  : _margin,
            ),
            sliver: feed == HomeFeed.volunteer
                ? Obx(
                    () => VolunteerFeedSliver(
                      controller: Get.find<VolunteerFeedController>(),
                      isPullToRefreshing: controller.isPullToRefreshing,
                    ),
                  )
                : Obx(() {
                    final isPullToRefreshing = controller.isPullToRefreshing;

                    return AdaptivePagedSliver<String?, EventCard>(
                      state: controller.pagingState,
                      fetchNextPage: controller.fetchNextPage,
                      eventTiles: true,
                      builderDelegate: PagedChildBuilderDelegate<EventCard>(
                        animateTransitions: true,
                        transitionDuration: Duration(milliseconds: 100),
                        itemBuilder: (context, item, index) => item,
                        firstPageProgressIndicatorBuilder: (_) =>
                            isPullToRefreshing
                            ? const SizedBox.shrink()
                            : Center(
                                child: CircularProgressIndicator.adaptive(),
                              ),
                        newPageProgressIndicatorBuilder: (_) =>
                            isPullToRefreshing
                            ? const SizedBox.shrink()
                            : Align(
                                alignment: Alignment.center,
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator.adaptive(),
                                ),
                              ),
                        noItemsFoundIndicatorBuilder: (_) =>
                            _Nothing(controller),
                        firstPageErrorIndicatorBuilder: (_) => Center(
                          child: EventsFirstPageErrorIndicator(
                            controller: controller,
                          ),
                        ),
                        newPageErrorIndicatorBuilder: (_) => Center(
                          child: Padding(
                            padding: EdgeInsetsGeometry.symmetric(
                              vertical: 5,
                              horizontal: 10,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: 200),
                              child: AppNormalButton(
                                text: '재시도',
                                onTap: () async {
                                  await controller.fetchNextPage();
                                },
                              ),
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
    });

    final content = useCupertinoRefreshControl
        ? scrollView
        : RefreshIndicator.noSpinner(
            onStatusChange: controller.updateRefreshIndicatorStatus,
            onRefresh: controller.onPullToRefresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: controller.onPullToRefreshScrollNotification,
              child: scrollView,
            ),
          );
    return Obx(() {
      final ready =
          controller.feed == HomeFeed.event &&
          controller.selectedTab == HomeTab.event &&
          !controller.onlyFinishedMode &&
          controller.searchQuery.value.isEmpty &&
          !controller.isPullToRefreshing &&
          !controller.pagingState.isLoading &&
          controller.pagingState.error == null &&
          (controller.pagingState.items?.isNotEmpty ?? false) &&
          !Get.find<SearchFilterService>().hasFilterChanges() &&
          Get.isRegistered<MainViewController>() &&
          Get.find<MainViewController>().pageIndex.value == 0 &&
          Get.isRegistered<EventSubscriptionPromptService>() &&
          Get.find<EventSubscriptionPromptService>().isSessionReady();
      return EventSubscriptionPrompt(canOffer: () => ready, child: content);
    });
  }
}

/// What the events list says when it has none, and the way out of conditions
/// that leave none.
class _Nothing extends StatelessWidget {
  const _Nothing(this.controller);

  final HomeViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    if (controller.selectedTab == HomeTab.bookmark) {
      return const NoBookmarkedItemIndicator();
    }
    final filters = Get.find<SearchFilterService>();
    final isNarrowed = filters.hasFilterChanges();
    if (controller.searchQuery.isNotEmpty) {
      return EmptyStateMessage(
        icon: Icons.search_off_rounded,
        title: '찾는 행사가 없어요',
        message: isNarrowed ? '지금 조건 안에서만 찾았어요.' : '행사나 주최 이름을 짧게 적어 보세요.',
        actionLabel: isNarrowed ? '모든 행사에서 찾기' : null,
        onAction: () => filters.resetFilter(false),
      );
    }
    if (!isNarrowed) return const NoSearchItemIndicator();
    return EmptyStateMessage(
      icon: Icons.search_off_rounded,
      title: '조건에 맞는 행사가 없어요',
      message: '조건을 줄이면 더 많은 행사를 볼 수 있어요.',
      actionLabel: '조건 모두 지우기',
      onAction: () => filters.resetFilter(false),
    );
  });
}
