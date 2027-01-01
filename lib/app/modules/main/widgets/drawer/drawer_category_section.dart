import 'dart:async';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_tile.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The places of the app that have no tab, large and with a picture, over the
/// settings and the ways to tell 듀잇 something.
class DrawerCategorySection extends StatelessWidget {
  const DrawerCategorySection({super.key});

  static void _close() => Get.find<MainViewController>().closeEndDrawer();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (DutyStore.current case final duty?)
        Obx(() => _places(context, isNurse: duty.isNurse))
      else
        _places(context, isNurse: true),
      const SizedBox(height: 12),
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

  /// Side by side, as long as their names have the room. A nurse has the
  /// roster on a tab.
  Widget _places(BuildContext context, {required bool isNurse}) {
    final stacks = isNurse || stacksForText(context);
    final hospitals = DrawerTile(
      picture: DecorItem.stethoscope,
      title: '병원 찾기',
      tint: const Color(0xFF6C7BFF),
      isWide: stacks,
      onTap: () {
        Get.toNamed(Routes.COMPANIES);
        _close();
      },
    );
    if (isNurse) return hospitals;
    final roster = DrawerTile(
      picture: DecorItem.chart,
      title: '근무표 쓰기',
      tint: const Color(0xFFFFA23A),
      isWide: stacks,
      onTap: () {
        _close();
        unawaited(DutyRoleSheet.show(context));
      },
    );
    if (stacks) {
      return Column(spacing: 10, children: [hospitals, roster]);
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Expanded(child: hospitals),
          Expanded(child: roster),
        ],
      ),
    );
  }
}
