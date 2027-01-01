import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_app_bar.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_event_card.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_header.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_job_card.dart';
import 'package:duty_it/app/modules/company/widgets/company_tile.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_banner.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_list_end_note.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/adaptive_paged_sliver.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/list_headings.dart';
import 'package:duty_it/app/widgets/list_page_intro.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class BookmarkView extends GetView<BookmarkViewController> {
  const BookmarkView({super.key});

  static const double _listTopSpacing = 16;

  @override
  Widget build(BuildContext context) {
    final scrollView = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      controller: controller.scrollController,
      slivers: [
        const DuitTopAppBarSliver(child: BookmarkAppBar()),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: FoldSafeHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListPageIntro(title: '내 북마크'),
                  HomeWidgetBanner(),
                ],
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: FoldSafeHeader(child: BookmarkHeader()),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: _listTopSpacing)),
        Obx(
          () => SliverPadding(
            padding: EdgeInsets.symmetric(
              horizontal: controller.isJobTab || controller.isVolunteerTab
                  ? 16 - ListingTile.inset
                  : 16,
            ),
            sliver: _list(),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );

    return RefreshIndicator(
      // The spinner comes in below the app bar, not behind it.
      edgeOffset: DuitTopAppBarSliver.extentOf(context),
      onRefresh: controller.onPullToRefresh,
      child: scrollView,
    );
  }

  Widget _list() {
    if (controller.isCompanyTab) return const _CompanyList();
    if (controller.isVolunteerTab) return const _VolunteerList();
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
          firstPageErrorIndicatorBuilder: (_) => _LoadError(
            title: '북마크한 행사를 불러오지 못했어요',
            onRetry: () => controller.fetchNextEventPage(clearPage: true),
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
        noMoreItemsIndicatorBuilder: (_) => Obx(
          () => JobListEndNote(filter: Get.find<JobFilterService>().filter),
        ),
        firstPageErrorIndicatorBuilder: (_) => _LoadError(
          title: '북마크한 채용공고를 불러오지 못했어요',
          onRetry: () => controller.fetchNextJobPage(clearPage: true),
        ),
        newPageErrorIndicatorBuilder: (_) =>
            _RetryButton(onTap: controller.fetchNextJobPage),
      ),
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

/// Stands where a whole list should be that could not be loaded.
class _LoadError extends StatelessWidget {
  const _LoadError({required this.title, required this.onRetry});

  final String title;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyStateMessage(
    icon: Icons.wifi_off_rounded,
    title: title,
    message: '연결 상태를 확인하고 다시 시도해 주세요.',
    actionLabel: '다시 시도',
    onAction: onRetry,
  );
}

/// Loads the rest of a list whose next page could not be loaded.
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

    final isEvents = tab == BookmarkContentTab.event;
    final isNarrowed = isEvents
        ? Get.find<SearchFilterService>().hasFilterChanges()
        : Get.find<JobFilterService>().hasFilterChanges();
    if (isNarrowed) {
      return EmptyStateMessage(
        icon: Icons.search_off_rounded,
        title: '조건에 맞는 북마크가 없어요',
        message: '조건을 지우면 북마크한 ${isEvents ? '행사' : '채용공고'}를 모두 볼 수 있어요.',
        actionLabel: '조건 모두 지우기',
        onAction: controller.resetCurrentFilter,
      );
    }

    return isEvents
        ? const NoBookmarkedItemIndicator()
        : const NoBookmarkedItemIndicator(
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
          child = _LoadError(
            title: '북마크한 병원을 불러오지 못했어요',
            onRetry: controller.fetchCompanies,
          );
        } else if (query.isNotEmpty) {
          child = EmptyStateMessage(
            icon: Icons.search_off_rounded,
            title: '북마크에 ‘$query’ 검색 결과가 없어요',
            message: '병원 찾기에서 더 많은 곳을 찾아볼 수 있어요.',
            actionLabel: '병원 찾기',
            onAction: controller.openCompanySearch,
          );
        } else {
          child = EmptyStateMessage(
            icon: Icons.apartment_rounded,
            title: '북마크한 병원이 없어요',
            message: '관심 있는 병원·시설을 북마크하고 새 공고 알림을 받아 보세요.',
            actionLabel: '병원 찾아보기',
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

/// The bookmarked volunteer programs, filtered by the search above them.
/// Programs still taking people come first; closed ones follow apart.
class _VolunteerList extends GetView<BookmarkViewController> {
  const _VolunteerList();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final programs = controller.visibleVolunteerPrograms;
      final query = controller.searchQuery.value;
      if (programs.isEmpty) {
        final Widget child;
        if (controller.isLoadingVolunteers.value) {
          child = const Padding(
            padding: EdgeInsets.only(top: 48),
            child: Center(child: CircularProgressIndicator.adaptive()),
          );
        } else if (controller.hasVolunteerError.value) {
          child = _LoadError(
            title: '북마크한 봉사를 불러오지 못했어요',
            onRetry: controller.fetchVolunteerBookmarks,
          );
        } else if (query.isNotEmpty) {
          child = EmptyStateMessage(
            icon: Icons.search_off_rounded,
            title: '‘$query’ 봉사가 북마크에 없어요',
            message: '봉사 목록에서 더 많은 봉사를 찾아볼 수 있어요.',
            actionLabel: '봉사 찾기',
            onAction: controller.openVolunteerFeed,
          );
        } else {
          child = EmptyStateMessage(
            icon: Icons.volunteer_activism_outlined,
            title: '북마크한 봉사가 없어요',
            message: '관심 있는 봉사를 북마크하면 마감 전에 알림을 보내 드려요.',
            actionLabel: '봉사 둘러보기',
            onAction: controller.openVolunteerFeed,
          );
        }
        return SliverToBoxAdapter(child: child);
      }
      final open = <Rx<VolunteerProgram>>[];
      final closed = <Rx<VolunteerProgram>>[];
      for (final programRx in programs) {
        (programRx.value.status == VolunteerStatus.closed ? closed : open).add(
          programRx,
        );
      }
      return SliverMainAxisGroup(
        slivers: [
          if (open.isNotEmpty) _programs(open),
          if (closed.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: ListGroupHeader('마감된 봉사 ${closed.length}개'),
            ),
            _programs(closed),
          ],
        ],
      );
    });
  }

  // Laid out as the other bookmarks are, in columns on a wide screen.
  Widget _programs(List<Rx<VolunteerProgram>> programs) =>
      AdaptivePagedSliver<int, Rx<VolunteerProgram>>(
        state: PagingState(
          pages: [programs],
          keys: const [0],
          hasNextPage: false,
          isLoading: false,
        ),
        fetchNextPage: () {},
        builderDelegate: PagedChildBuilderDelegate<Rx<VolunteerProgram>>(
          itemBuilder: (_, programRx, _) => Obx(
            () => VolunteerProgramTile(
              key: ValueKey(programRx.value.id),
              program: programRx.value,
              leadsWithTitle: controller.searchQuery.isNotEmpty,
              onTap: () => controller.openVolunteer(programRx),
              onBookmarkTap: () {
                HapticFeedback.mediumImpact();
                controller.unbookmarkVolunteer(programRx);
              },
            ),
          ),
        ),
      );
}
