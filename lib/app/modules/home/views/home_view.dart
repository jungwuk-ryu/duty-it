import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/cupertino.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/event_card.dart';
import 'package:duty_it/app/modules/home/widgets/events_first_page_error_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/home/widgets/home_header.dart';
import 'package:duty_it/app/modules/home/widgets/home_feed_tabs.dart';
import 'package:duty_it/app/modules/home/widgets/event_subscription_prompt.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_feed_sliver.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_header.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/event_subscription_prompt_service.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/list_page_intro.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:persistent_header_adaptive/persistent_header_adaptive.dart';

class HomeView extends GetView<HomeViewController> {
  const HomeView({super.key});

  static const double _listTopSpacing = 16;
  static const double _refreshIndicatorAreaHeight = 48;
  static const double _iosRefreshTriggerPullDistance = 64;
  static const double _iosRefreshIndicatorExtent = 44;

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
          SliverAppBar(
            toolbarHeight: DuitTopAppBar.height,
            backgroundColor: context.colors.canvas,
            surfaceTintColor: context.colors.canvas,
            elevation: 0,
            floating: true,
            snap: true,
            automaticallyImplyLeading: false,
            actions: <Widget>[Container()],
            leading: SizedBox.shrink(),
            flexibleSpace: FlexibleSpaceBar(
              background: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: HomeAppBar(),
              ),
            ),
          ),

          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: FoldSafeHeader(
                child: ListPageIntro(
                  title: '행사·봉사',
                  description: '관심 분야와 일정에 맞는 행사와 봉사를 찾아보세요.',
                ),
              ),
            ),
          ),

          AdaptiveHeightSliverPersistentHeader(
            pinned: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FoldSafeHeader(
                // The header keeps its child until its height changes, so the
                // tabs follow the feed on their own.
                child: Obx(
                  () => HomeFeedTabs(
                    selected: controller.feed,
                    onSelected: (feed) => controller.feed = feed,
                  ),
                ),
              ),
            ),
          ),

          // Each feed's header and list start afresh when the feed changes.
          AdaptiveHeightSliverPersistentHeader(
            key: ValueKey((#header, feed)),
            pinned: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FoldSafeHeader(
                child: switch (feed) {
                  HomeFeed.event => HomeHeader(controller: controller),
                  HomeFeed.volunteer => VolunteerHeader(
                    controller: Get.find<VolunteerFeedController>(),
                  ),
                },
              ),
            ),
          ),

          if (useCupertinoRefreshControl)
            CupertinoSliverRefreshControl(
              refreshTriggerPullDistance: _iosRefreshTriggerPullDistance,
              refreshIndicatorExtent: _iosRefreshIndicatorExtent,
              onRefresh: controller.onPullToRefresh,
            )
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
                      : _listTopSpacing,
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

          if (useCupertinoRefreshControl)
            const SliverToBoxAdapter(child: SizedBox(height: _listTopSpacing)),

          SliverPadding(
            key: ValueKey((#list, feed)),
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
                        noItemsFoundIndicatorBuilder: (_) {
                          HomeTab tab = controller.selectedTab;
                          if (tab == HomeTab.bookmark) {
                            return NoBookmarkedItemIndicator();
                          }

                          return NoSearchItemIndicator();
                        },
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
