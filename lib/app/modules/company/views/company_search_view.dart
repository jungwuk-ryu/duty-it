import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:duty_it/app/modules/company/controllers/company_search_controller.dart';
import 'package:duty_it/app/modules/company/views/company_detail_view.dart';
import 'package:duty_it/app/modules/company/widgets/company_empty_state.dart';
import 'package:duty_it/app/modules/company/widgets/company_tile.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

/// Finds a company to follow: the companies hiring most until a name is
/// typed, then the companies with that name.
class CompanySearchView extends GetView<CompanySearchController> {
  const CompanySearchView({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: const Text('회사 찾기'),
      onBack: Get.back,
      body: _ReloadForAccount(
        onSignedIn: controller.reloadForAccount,
        child: DisplayFeatureSubScreen(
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
              child: RefreshIndicator.adaptive(
                onRefresh: controller.refreshResults,
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SearchHeader(
                        search: HomeSearchBar(
                          controller: controller.searchController,
                          hintText: '회사명으로 찾아보세요',
                          filled: true,
                        ),
                        background: context.colors.canvas,
                        extent: _SearchHeader.extentFor(context),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Obx(
                        () => _ListHeader(
                          browsing: controller.isBrowsing,
                          total: controller.total.value,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: Obx(
                        () => PagedSliverList<int, Company>(
                          state: controller.state,
                          fetchNextPage: controller.fetchNextPage,
                          builderDelegate: PagedChildBuilderDelegate<Company>(
                            animateTransitions: true,
                            itemBuilder: (_, company, index) => CompanyTile(
                              key: ValueKey(company.id),
                              company: company,
                              query: controller.query.value,
                              rank: controller.isBrowsing ? index + 1 : null,
                              onTap: () => CompanyDetailView.open(company),
                            ),
                            firstPageProgressIndicatorBuilder: (_) =>
                                const _Loading(),
                            newPageProgressIndicatorBuilder: (_) =>
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Center(
                                    child: SizedBox.square(
                                      dimension: 20,
                                      child:
                                          CircularProgressIndicator.adaptive(),
                                    ),
                                  ),
                                ),
                            noItemsFoundIndicatorBuilder: (_) =>
                                controller.isBrowsing
                                ? const CompanyEmptyState(
                                    icon: Icons.apartment_rounded,
                                    title: '아직 채용 중인 회사가 없어요',
                                    message: '회사명을 입력하면 공고가 없는 회사도 찾을 수 있어요.',
                                  )
                                : CompanyEmptyState(
                                    icon: Icons.search_off_rounded,
                                    title:
                                        '‘${controller.query.value}’ 회사를 찾지 못했어요',
                                    message: '회사명의 일부만 입력하거나 다른 이름으로 찾아보세요.',
                                  ),
                            firstPageErrorIndicatorBuilder: (_) =>
                                CompanyEmptyState(
                                  icon: Icons.wifi_off_rounded,
                                  title: '회사 목록을 불러오지 못했어요',
                                  message: '연결 상태를 확인하고 다시 시도해 주세요.',
                                  actionLabel: '다시 시도',
                                  onAction: controller.retry,
                                ),
                            newPageErrorIndicatorBuilder: (_) => Center(
                              child: TextButton(
                                onPressed: controller.retry,
                                child: const Text('더 불러오기'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Searches again once a sign-in started from this page finishes: the rows a
/// guest got carry none of the account's bookmarks, so a heart tapped on one
/// could take away a bookmark the account already has.
class _ReloadForAccount extends StatefulWidget {
  const _ReloadForAccount({required this.onSignedIn, required this.child});

  final Future<void> Function() onSignedIn;
  final Widget child;

  @override
  State<_ReloadForAccount> createState() => _ReloadForAccountState();
}

class _ReloadForAccountState extends State<_ReloadForAccount>
    with SignInRefresh {
  @override
  void onSignedIn() => unawaited(widget.onSignedIn());

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SearchHeader extends SliverPersistentHeaderDelegate {
  const _SearchHeader({
    required this.search,
    required this.background,
    required this.extent,
  });

  final Widget search;
  final Color background;
  final double extent;

  /// The search bar grows with the text size.
  static double extentFor(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) * 1.4 + 16 + 20;

  @override
  double get minExtent => extent < 68 ? 68 : extent;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => ColoredBox(
    color: background,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Align(alignment: Alignment.topCenter, child: search),
    ),
  );

  @override
  bool shouldRebuild(_SearchHeader oldDelegate) =>
      oldDelegate.background != background || oldDelegate.extent != extent;
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.browsing, required this.total});

  final bool browsing;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = browsing
        ? '지금 채용이 활발한 회사'
        : total == null
        ? '검색 결과'
        : '검색 결과 ${CompanyText.count(total!)}곳';
    // One sentence a line, so neither wraps to a word on its own.
    final subtitle = browsing
        ? '진행 중인 공고가 많은 순서예요.\n북마크하면 새 공고를 놓치지 않아요.'
        : '이름이 정확히 같은 회사부터 보여드려요.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                color: colors.text,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -.3,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppUtils.keepWords(subtitle),
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        for (var i = 0; i < 6; i++)
          Container(
            height: 92,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: colors.mutedSurface.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
      ],
    );
  }
}
