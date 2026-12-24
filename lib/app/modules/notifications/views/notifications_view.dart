import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/notifications/models/notification_summary.dart';
import 'package:duty_it/app/modules/notifications/widgets/notification_item.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/notifications_view_controller.dart';

/// The alarm list under a blurred bar, grouped by the day each alarm came.
class NotificationsView extends GetView<NotificationsViewController> {
  const NotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: const Text('알림'),
      onBack: AppUtils.back,
      extendBodyBehindAppBar: true,
      actions: IconButton(
        tooltip: '알림 설정',
        onPressed: controller.openNotificationSettings,
        icon: Icon(
          Icons.settings_outlined,
          color: context.colors.text,
          size: 24,
        ),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(DuitAppBarActions.buttonExtent),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      body: DisplayFeatureSubScreen(
        child: SafeArea(
          // The list runs on under the home indicator.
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
              builder: (context) => _list(MediaQuery.paddingOf(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(EdgeInsets inset) => RefreshIndicator.adaptive(
    // Pull out from under the bar, not from behind it.
    edgeOffset: inset.top,
    onRefresh: controller.refreshNotificationList,
    child: Obx(() {
      final items = controller.filteredNotifications;
      final tab = controller.selectedTab.value;
      final condition = controller.conditionMessage;
      // Keywords name the reason for a keyword alarm once they load.
      final subscriptions = controller.subscriptions.toList();
      final now = NotificationSummary.clock();
      return NotificationListener<Notification>(
        onNotification: (notification) {
          final metrics = switch (notification) {
            ScrollNotification(:final metrics) => metrics,
            // Alarms that do not fill the screen, as on a tab that few of
            // them belong to, leave nothing to scroll.
            ScrollMetricsNotification(:final metrics) => metrics,
            _ => null,
          };
          if (metrics != null &&
              controller.hasNextPage &&
              items.isNotEmpty &&
              metrics.extentAfter < 240) {
            controller.fetchNotificationList();
          }
          return false;
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: inset.top)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _NotificationTabs(
                  selected: tab,
                  onSelected: controller.selectTab,
                ),
              ),
            ),
            if (condition != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: _ConditionCard(
                    title: condition,
                    message: tab == NotificationTab.volunteer
                        ? '조건을 정하면 새 봉사를 알려 드려요'
                        : '조건을 정하면 새 공고를 알려 드려요',
                    onTap: controller.openSelectedConditionSettings,
                  ),
                ),
              ),
            if (controller.isInitialLoading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _InitialLoadingIndicator(),
              )
            else if (items.isEmpty && controller.pageError != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _ErrorIndicator(
                  onRetry: controller.retryNotificationList,
                ),
              )
            else if (items.isEmpty && controller.isLoadingMore)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _ResolvingFilteredTabIndicator(),
              )
            else if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyNotificationIndicator(
                  tab: tab,
                  // The condition card above already leads to settings.
                  onOpenSettings: condition == null
                      ? controller.openNotificationSettings
                      : null,
                ),
              )
            else
              for (final (index, (period, alarms)) in _daysOf(
                items,
                now,
              ).indexed) ...[
                SliverToBoxAdapter(
                  child: _SectionHeader(period, first: index == 0),
                ),
                SliverList.builder(
                  itemCount: alarms.length,
                  itemBuilder: (_, i) => NotificationItem(
                    alarms[i],
                    key: ValueKey(alarms[i].id),
                    summary: NotificationSummary.of(
                      alarms[i],
                      subscriptions: subscriptions,
                      now: now,
                    ),
                  ),
                ),
              ],
            if (items.isNotEmpty && controller.isLoadingMore)
              const SliverToBoxAdapter(child: _NextPageLoadingIndicator()),
            if (items.isNotEmpty && controller.pageError != null)
              SliverToBoxAdapter(
                child: _NextPageErrorIndicator(
                  onRetry: controller.retryNotificationList,
                ),
              ),
            SliverToBoxAdapter(child: SizedBox(height: inset.bottom + 32)),
          ],
        ),
      );
    }),
  );

  /// The alarms by the day group each came in. The server lists them newest
  /// first, so each group comes once.
  static List<(NotificationPeriod, List<AppNotification>)> _daysOf(
    List<AppNotification> items,
    DateTime now,
  ) {
    final days = <(NotificationPeriod, List<AppNotification>)>[];
    for (final item in items) {
      final period = NotificationPeriod.of(item.createdAt, now);
      if (days.isNotEmpty && days.last.$1 == period) {
        days.last.$2.add(item);
      } else {
        days.add((period, [item]));
      }
    }
    return days;
  }
}

class _NotificationTabs extends StatelessWidget {
  const _NotificationTabs({required this.selected, required this.onSelected});

  final NotificationTab selected;
  final ValueChanged<NotificationTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (index, (tab, name)) in const [
          (NotificationTab.all, '전체'),
          (NotificationTab.event, '행사'),
          (NotificationTab.volunteer, '봉사'),
          (NotificationTab.job, '채용'),
        ].indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          CategoryTag(
            compact: true,
            name: name,
            isSelected: selected == tab,
            onTap: () => onSelected(tab),
          ),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.period, {required this.first});

  final NotificationPeriod period;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, first ? 20 : 30, 20, 8),
      child: Semantics(
        header: true,
        child: Text(
          period.label,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -.3,
            height: 1.40,
          ),
        ),
      ),
    );
  }
}

/// Leads to the conditions of the selected tab while it has none.
class _ConditionCard extends StatelessWidget {
  const _ConditionCard({
    required this.title,
    required this.message,
    required this.onTap,
  });

  final String title;
  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark
          ? colors.mutedSurface
          : colors.mutedSurface.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: colors.text.withValues(alpha: .06),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              IconTile(Icons.tune_rounded, background: colors.surface),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppUtils.keepWords(title),
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.40,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppUtils.keepWords(message),
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 12.5,
                        height: 1.40,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: colors.secondaryText.withValues(alpha: .7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InitialLoadingIndicator extends StatelessWidget {
  const _InitialLoadingIndicator();

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator.adaptive());
  }
}

class _ResolvingFilteredTabIndicator extends StatelessWidget {
  const _ResolvingFilteredTabIndicator();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator.adaptive(),
      ),
    );
  }
}

class _NextPageLoadingIndicator extends StatelessWidget {
  const _NextPageLoadingIndicator();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator.adaptive(),
        ),
      ),
    );
  }
}

class _EmptyNotificationIndicator extends StatelessWidget {
  const _EmptyNotificationIndicator({required this.tab, this.onOpenSettings});

  final NotificationTab tab;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (title, description) = switch (tab) {
      NotificationTab.all => (
        '아직 받은 알림이 없어요',
        '북마크한 행사의 일정과\n조건에 맞는 새 공고를 알려 드려요',
      ),
      NotificationTab.event => (
        '받은 행사 알림이 없어요',
        '북마크한 행사의 일정과\n조건에 맞는 새 행사를 알려 드려요',
      ),
      NotificationTab.volunteer => (
        '받은 봉사 알림이 없어요',
        '북마크한 봉사의 마감과\n조건에 맞는 새 봉사를 알려 드려요',
      ),
      NotificationTab.job => ('받은 채용 알림이 없어요', '조건에 맞는 새 채용공고를 알려 드려요'),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 56),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colors.mutedSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 30,
                color: colors.icon,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.40,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.50),
            ),
            if (onOpenSettings case final onOpenSettings?) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onOpenSettings,
                style: TextButton.styleFrom(foregroundColor: colors.accent),
                child: const Text(
                  '알림 설정',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorIndicator extends StatelessWidget {
  final Future<void> Function() onRetry;

  const _ErrorIndicator({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: _RetryButton(message: '알림을 불러오지 못했어요', onRetry: onRetry),
    );
  }
}

class _NextPageErrorIndicator extends StatelessWidget {
  final Future<void> Function() onRetry;

  const _NextPageErrorIndicator({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: _RetryButton(message: '더 불러오지 못했어요', onRetry: onRetry),
      ),
    );
  }
}

class _RetryButton extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const _RetryButton({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onRetry,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              style: TextStyle(
                color: context.colors.icon,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.60,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '다시 시도',
              style: TextStyle(
                color: context.colors.accent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.60,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
