import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_tile.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The hospitals, the settings and the ways to tell 듀잇 something. Whoever
/// looks for a hospital finds them large and with a picture; a nurse has one.
class DrawerCategorySection extends StatelessWidget {
  const DrawerCategorySection({super.key});

  static void _close() => Get.find<MainViewController>().closeEndDrawer();

  static void _openHospitals() {
    Get.toNamed(Routes.COMPANIES);
    _close();
  }

  @override
  Widget build(BuildContext context) => switch (DutyStore.current) {
    final duty? => Obx(() => _menu(isNurse: duty.isNurse)),
    null => _menu(isNurse: false),
  };

  Widget _menu({required bool isNurse}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!isNurse) ...[
        const DrawerTile(
          picture: DecorItem.stethoscope,
          title: '병원 찾기',
          tint: Color(0xFF6C7BFF),
          onTap: _openHospitals,
        ),
        const SizedBox(height: 12),
      ],
      SettingsGroup(
        children: [
          SettingsTile(
            icon: Icons.settings_outlined,
            title: '앱 설정',
            trailing: const SettingsChevron(),
            onTap: () {
              Get.toNamed(Routes.SETTINGS);
              _close();
            },
          ),
          if (isNurse)
            const SettingsTile(
              icon: Icons.local_hospital_outlined,
              title: '병원 찾기',
              trailing: SettingsChevron(),
              onTap: _openHospitals,
            ),
          SettingsTile(
            icon: Icons.campaign_outlined,
            title: '행사 제보하기',
            trailing: const SettingsExternalLinkIcon(),
            onTap: () {
              WebPage.open('https://www.dutyit.net/submit-event');
              _close();
            },
          ),
          SettingsTile(
            icon: Icons.chat_bubble_outline_rounded,
            title: '피드백 남기기',
            trailing: const SettingsExternalLinkIcon(),
            onTap: () {
              WebPage.open('https://forms.gle/YEUFTzspFMu6xoNW8');
              _close();
            },
          ),
        ],
      ),
    ],
  );
}
