import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_profile_card.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/settings_view_controller.dart';

class SettingsView extends GetView<SettingsViewController> {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: const Text('앱 설정'),
      onBack: Get.back,
      // Cards scroll under the blurred bar, as on the event and job pages.
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _AmbientGlow(),
          DisplayFeatureSubScreen(
            child: SafeArea(
              top: false,
              minimum: EdgeInsets.only(
                left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
                right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
              ),
              child: AdaptiveContent(
                maxWidth: 720,
                avoidFold: false,
                child: Builder(
                  // Below the Scaffold, the top padding includes the bar.
                  builder: (context) => _content(MediaQuery.paddingOf(context)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(EdgeInsets inset) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, inset.top + 8, 16, 0),
          sliver: SliverList.list(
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
              const SizedBox(height: 32),
              SettingsGroup(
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
                  SettingsTile(
                    icon: Icons.article_outlined,
                    title: '오픈소스 라이선스',
                    trailing: const SettingsChevron(),
                    onTap: _openLicenses,
                  ),
                ],
              ),
            ],
          ),
        ),
        // Short pages keep the footer at the bottom; long ones (large text,
        // landscape) scroll it in after the groups.
        SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
              child: Obx(
                () => _SettingsFooter(version: controller.appVersion.value),
              ),
            ),
          ),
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

/// A faint brand-red light from the top corner that lifts the page off a
/// flat white, and shows through the blurred bar.
class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.colors.accent;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(1.1, -1.15),
            radius: 1.25,
            colors: [
              accent.withValues(alpha: dark ? .16 : .11),
              accent.withValues(alpha: 0),
            ],
          ),
        ),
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
