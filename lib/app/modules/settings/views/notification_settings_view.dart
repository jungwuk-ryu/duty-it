import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class NotificationSettingsView extends GetView<NotificationSettingsController> {
  const NotificationSettingsView({super.key});

  static bool get _showJobBookmarkAlertSetting => false;

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: '알림 설정',
      onRefresh: controller.refreshSettings,
      children: [
        Obx(
          () => SettingsGroup(
            title: '일반',
            children: [
              SettingsToggleTile(
                icon: Icons.notifications_none_rounded,
                title: '푸시 알림',
                checked: controller.pushNoti,
                onToggle: controller.togglePushNoti,
              ),
              SettingsToggleTile(
                icon: Icons.bookmark_border_rounded,
                title: '북마크 알림',
                subtitle: '북마크한 행사·봉사의 일정과 마감 안내',
                checked: controller.bookmarkNoti,
                onToggle: controller.toggleBookmarkNoti,
              ),
              SettingsToggleTile(
                icon: Icons.event_outlined,
                title: '캘린더 알림',
                subtitle: '북마크한 일정을 알려드려요',
                checked: controller.calendarNoti,
                onToggle: controller.toggleCalendarNoti,
              ),
              SettingsToggleTile(
                icon: Icons.campaign_outlined,
                title: '혜택 및 소식 알림',
                subtitle: '서비스 소식과 혜택 정보',
                checked: controller.marketingNoti,
                onToggle: controller.toggleMarketingNoti,
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Obx(
          () => SettingsGroup(
            title: '행사',
            children: [
              SettingsToggleTile(
                icon: Icons.manage_search_rounded,
                title: '행사공고 맞춤 알림',
                subtitle: '조건에 맞는 새 공고 안내',
                checked: controller.eventCustomNoti,
                onToggle: controller.toggleEventCustomNoti,
              ),
              _FilterTile(
                count: controller.eventCustomCount,
                onTap: () =>
                    controller.openCustomFilter(NotificationFilterMode.event),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Obx(
          () => SettingsGroup(
            title: '봉사',
            children: [
              SettingsToggleTile(
                icon: Icons.manage_search_rounded,
                title: '봉사 맞춤 알림',
                subtitle: '조건에 맞는 새 봉사 안내',
                checked: controller.volunteerCustomNoti,
                onToggle: controller.toggleVolunteerCustomNoti,
              ),
              _FilterTile(
                count: controller.volunteerCustomCount,
                onTap: () => controller.openCustomFilter(
                  NotificationFilterMode.volunteer,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Obx(
          () => SettingsGroup(
            title: '채용',
            children: [
              if (_showJobBookmarkAlertSetting)
                SettingsToggleTile(
                  icon: Icons.bookmark_border_rounded,
                  title: '북마크한 채용공고 알림',
                  subtitle: '서버 지원 전까지 맞춤 알림으로 받아볼 수 있어요',
                  checked: false,
                  enabled: false,
                  onToggle: () async {},
                ),
              SettingsToggleTile(
                icon: Icons.manage_search_rounded,
                title: '채용공고 맞춤 알림',
                subtitle: '조건에 맞는 새 공고 안내',
                checked: controller.jobCustomNoti,
                onToggle: controller.toggleJobCustomNoti,
              ),
              _FilterTile(
                count: controller.jobCustomCount,
                onTap: () =>
                    controller.openCustomFilter(NotificationFilterMode.job),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Opens the conditions of a group's custom alert; greyed out until the
/// alert has one, since turning the alert on is how the first is chosen.
class _FilterTile extends StatelessWidget {
  const _FilterTile({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = count > 0;
    return SettingsTile(
      icon: Icons.tune_rounded,
      title: '맞춤 알림 조건',
      subtitle: enabled ? '조건 $count개' : null,
      trailing: const SettingsChevron(),
      enabled: enabled,
      onTap: onTap,
    );
  }
}
