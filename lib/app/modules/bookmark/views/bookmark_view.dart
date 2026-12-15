import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_app_bar.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_event_card.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_header.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_job_card.dart';
import 'package:duty_it/app/modules/company/widgets/company_empty_state.dart';
import 'package:duty_it/app/modules/company/widgets/company_tile.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_banner.dart';
import 'package:duty_it/app/modules/job/widgets/job_filter_empty_indicator.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/list_page_intro.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:persistent_header_adaptive/persistent_header_adaptive.dart';

class BookmarkView extends GetView<BookmarkViewController> {
  const BookmarkView({super.key});

  static const double _listTopSpacing = 16;

  @override
  Widget build(BuildContext context) {
    final scrollView = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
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
          actions: <Widget>[SizedBox.shrink()],
          leading: SizedBox.shrink(),
          flexibleSpace: FlexibleSpaceBar(
            background: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: BookmarkAppBar(),
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: FoldSafeHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListPageIntro(
                    title: '내 북마크',
                    description: '다시 보고 싶은 행사, 채용 공고, 회사를 모아보세요.',
                  ),
                  HomeWidgetBanner(),
                ],
              ),
            ),
          ),
        ),
        const AdaptiveHeightSliverPersistentHeader(
          pinned: true,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: FoldSafeHeader(child: BookmarkHeader()),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: _listTopSpacing)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: Obx(() {
            if (controller.isCompanyTab) return const _CompanyList();
            if (controller.isEventTab) {
              return AdaptivePagedSliver<String?, Rx<Event>>(
                state: controller.eventPagingState,
                fetchNextPage: controller.fetchNextEventPage,
                eventTiles: true,
                builderDelegate: PagedChildBuilderDelegate<Rx<Event>>(
                  animateTransitions: true,
                  transitionDuration: const Duration(milliseconds: 100),
                  itemBuilder: (_, item, _) => BookmarkEventCard(eventRx: item),
                  firstPageProgressIndicatorBuilder: (_) =>
                      const Center(child: CircularProgressIndicator.adaptive()),
                  newPageProgressIndicatorBuilder: (_) =>
                      const _NewPageProgressIndicator(),
                  noItemsFoundIndicatorBuilder: (_) =>
                      _NoBookmarkItems(tab: controller.selectedTab),
                  firstPageErrorIndicatorBuilder: (_) => _RetryButton(
                    onTap: () => controller.fetchNextEventPage(clearPage: true),
                  ),
                  newPageErrorIndicatorBuilder: (_) =>
                      _RetryButton(onTap: controller.fetchNextEventPage),
                ),
              );
            }

            return AdaptivePagedSliver<String?, Rx<JobPosting>>(
              state: controller.jobPagingState,
              fetchNextPage: controller.fetchNextJobPage,
              builderDelegate: PagedChildBuilderDelegate<Rx<JobPosting>>(
                animateTransitions: true,
                transitionDuration: const Duration(milliseconds: 100),
                itemBuilder: (_, item, _) => BookmarkJobCard(jobRx: item),
                firstPageProgressIndicatorBuilder: (_) =>
                    const Center(child: CircularProgressIndicator.adaptive()),
                newPageProgressIndicatorBuilder: (_) =>
                    const _NewPageProgressIndicator(),
                noItemsFoundIndicatorBuilder: (_) =>
                    _NoBookmarkItems(tab: controller.selectedTab),
                firstPageErrorIndicatorBuilder: (_) => _RetryButton(
                  onTap: () => controller.fetchNextJobPage(clearPage: true),
                ),
                newPageErrorIndicatorBuilder: (_) =>
                    _RetryButton(onTap: controller.fetchNextJobPage),
              ),
            );
          }),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );

    return RefreshIndicator(
      onRefresh: controller.onPullToRefresh,
      child: scrollView,
    );
  }
}

class _NewPageProgressIndicator extends StatelessWidget {
  const _NewPageProgressIndicator();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.center,
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator.adaptive(),
      ),
    );
  }
}

class _RetryButton extends StatelessWidget {
  final VoidCallback onTap;

  const _RetryButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: AppNormalButton(text: '재시도', onTap: onTap),
      ),
    );
  }
}

class _NoBookmarkItems extends GetView<BookmarkViewController> {
  final BookmarkContentTab tab;

  const _NoBookmarkItems({required this.tab});

  @override
  Widget build(BuildContext context) {
    final hasSearchQuery = controller.searchQuery.value.isNotEmpty;
    if (hasSearchQuery) return const NoSearchItemIndicator();

    if (tab == BookmarkContentTab.event) {
      if (Get.find<SearchFilterService>().hasFilterChanges()) {
        return const NoSearchItemIndicator(text: '필터에 부합하는 행사가 없습니다.');
      }

      return const NoBookmarkedItemIndicator();
    }

    if (Get.find<JobFilterService>().hasFilterChanges()) {
      return const JobFilterEmptyIndicator();
    }

    return const NoBookmarkedItemIndicator(
      text: '북마크된 채용공고가 없습니다.\n채용 리스트에서 북마크를 추가해보세요.',
    );
  }
}

/// The bookmarked companies, filtered by the search above them.
class _CompanyList extends GetView<BookmarkViewController> {
  const _CompanyList();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final companies = controller.visibleCompanies;
      final query = controller.searchQuery.value;
      if (companies.isEmpty) {
        final Widget child;
        if (controller.isLoadingCompanies.value) {
          child = const Padding(
            padding: EdgeInsets.only(top: 48),
            child: Center(child: CircularProgressIndicator.adaptive()),
          );
        } else if (controller.hasCompanyError.value) {
          child = CompanyEmptyState(
            icon: Icons.wifi_off_rounded,
            title: '북마크한 회사를 불러오지 못했어요',
            message: '연결 상태를 확인하고 다시 시도해 주세요.',
            actionLabel: '다시 시도',
            onAction: controller.fetchCompanies,
          );
        } else if (query.isNotEmpty) {
          child = CompanyEmptyState(
            icon: Icons.search_off_rounded,
            title: '‘$query’ 회사가 북마크에 없어요',
            message: '회사 찾기에서 모든 회사를 찾아볼 수 있어요.',
            actionLabel: '회사 찾기',
            onAction: controller.openCompanySearch,
          );
        } else {
          child = CompanyEmptyState(
            icon: Icons.apartment_rounded,
            title: '북마크한 회사가 없어요',
            message: '관심 있는 병원이나 기관을 북마크하고 새 공고 알림을 받아 보세요.',
            actionLabel: '회사 찾아보기',
            onAction: controller.openCompanySearch,
          );
        }
        return SliverToBoxAdapter(child: child);
      }
      return SliverList.builder(
        itemCount: companies.length,
        itemBuilder: (_, index) => CompanyTile(
          key: ValueKey(companies[index].id),
          company: companies[index],
          query: query,
          onTap: () => controller.openCompany(companies[index]),
        ),
      );
    });
  }
}
