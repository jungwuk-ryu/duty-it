import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_settings_group.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_group.dart';
import 'package:duty_it/app/modules/settings/widgets/calendar_apps_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_profile_card.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_segmented_tile.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/settings_view_controller.dart';

class SettingsView extends GetView<SettingsViewController> {
  const SettingsView({super.key});

  static const _themeSegments = [
    AppSegment(
      value: ThemeMode.system,
      icon: Icons.brightness_auto_outlined,
      label: '시스템',
    ),
    AppSegment(
      value: ThemeMode.light,
      icon: Icons.light_mode_outlined,
      label: '라이트',
    ),
    AppSegment(
      value: ThemeMode.dark,
      icon: Icons.dark_mode_outlined,
      label: '다크',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: '앱 설정',
      footer: Obx(() => _SettingsFooter(version: controller.appVersion.value)),
      children: [
        // Follows the profile, e.g. a nickname changed in account settings.
        Obx(
          () => SettingsProfileCard(
            signedIn: controller.isSignedIn,
            name: controller.accountName,
            email: controller.accountEmail,
            onTap: controller.openAccount,
          ),
        ),
        const PlusGroup(margin: EdgeInsets.only(top: 32)),
        const SizedBox(height: 32),
        // A guest who signs in from here gets the notification settings too.
        Obx(
          () => SettingsGroup(
            title: '일반',
            children: [
              if (controller.canManageNotifications)
                SettingsTile(
                  icon: Icons.notifications_none_rounded,
                  title: '알림 설정',
                  subtitle: '푸시, 캘린더, 맞춤 공고 알림',
                  trailing: const SettingsChevron(),
                  onTap: controller.openNotificationSettings,
                ),
              Obx(
                () => SettingsToggleTile(
                  icon: Icons.calendar_month_outlined,
                  title: '휴대폰 캘린더 일정 보기',
                  subtitle: '듀잇 캘린더에 함께 표시돼요',
                  checked: controller.includeDeviceEvents,
                  onToggle: controller.toggleIncludeDeviceEvents,
                ),
              ),
              if (controller.includeDeviceEvents) const CalendarAppsTile(),
              if (controller.offersNearby)
                Obx(
                  () => SettingsToggleTile(
                    icon: Icons.near_me_outlined,
                    title: '위치 정보 이용',
                    subtitle: controller.locationConsented
                        ? '내 주변 공고의 거리 계산에 써요'
                        : '내 주변 공고를 보려면 동의가 필요해요',
                    checked: controller.locationConsented,
                    onToggle: controller.toggleLocationConsent,
                  ),
                ),
              if (controller.hasHomeWidgets)
                SettingsTile(
                  icon: Icons.widgets_outlined,
                  title: '홈 화면 위젯',
                  subtitle: controller.homeWidgetNames,
                  trailing: const SettingsChevron(),
                  onTap: controller.openHomeWidgetSettings,
                ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        if (controller.hasDutyRoster) ...[
          const DutySettingsGroup(),
          const SizedBox(height: 32),
        ],
        SettingsGroup(
          title: '화면',
          children: [
            Obx(() {
              final mode = controller.themeMode;
              return SettingsSegmentedTile<ThemeMode>(
                icon: Icons.contrast_rounded,
                title: '테마',
                subtitle: switch (mode) {
                  ThemeMode.system => '기기 설정에 맞춰 바뀌어요',
                  ThemeMode.light => '항상 밝은 화면으로 보여요',
                  ThemeMode.dark => '항상 어두운 화면으로 보여요',
                },
                segments: _themeSegments,
                selected: mode,
                onSelected: controller.selectThemeMode,
              );
            }),
          ],
        ),
        const SizedBox(height: 32),
        SettingsGroup(
          title: '정보',
          children: [
            SettingsTile(
              icon: Icons.mail_outline_rounded,
              title: '문의하기',
              subtitle: SettingsViewController.contactEmail,
              trailing: const SettingsExternalLinkIcon(),
              onTap: controller.contactByEmail,
            ),
            SettingsTile(
              icon: Icons.privacy_tip_outlined,
              title: '개인정보 처리방침',
              trailing: const SettingsExternalLinkIcon(),
              onTap: controller.openPrivacyPolicy,
            ),
            if (controller.offersNearby)
              SettingsTile(
                icon: Icons.location_on_outlined,
                title: '위치기반서비스 이용약관',
                trailing: const SettingsExternalLinkIcon(),
                onTap: controller.openLocationTerms,
              ),
            SettingsTile(
              icon: Icons.article_outlined,
              title: '오픈소스 라이선스',
              trailing: const SettingsChevron(),
              onTap: _openLicenses,
            ),
          ],
        ),
      ],
    );
  }

  void _openLicenses() {
    final version = controller.appVersion.value;
    Get.to(
      () => LicensePage(
        applicationName: '듀잇',
        applicationVersion: version.isEmpty ? null : version,
      ),
    );
  }
}

class _SettingsFooter extends StatelessWidget {
  const _SettingsFooter({required this.version});

  static const _registrationNumber =
      '직업정보제공사업 신고번호: J1205020260001\n(서울북부 제2026-1호)';

  final String version;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Wraps the version under the name when large text needs the room.
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  Assets.icons.logo.path,
                  width: 15,
                  height: 15,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 6),
                Text(
                  '듀잇',
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.2,
                    height: 1.3,
                  ),
                ),
              ],
            ),
            if (version.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: ShapeDecoration(
                  color: colors.mutedSurface,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  '버전 $version',
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _registrationNumber,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w400,
            height: 1.55,
          ),
        ),
      ],
    );
  }
}
