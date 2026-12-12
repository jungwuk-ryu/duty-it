import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';

class DrawerCategorySection extends StatelessWidget {
  const DrawerCategorySection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PageItemButton(
          icon: Icons.apartment_rounded,
          title: "회사 찾기",
          onTap: () {
            Get.toNamed(Routes.COMPANIES);
            Get.find<MainViewController>().closeEndDrawer();
          },
        ),
        _PageItemButton(
          icon: Icons.settings_outlined,
          title: "앱 설정",
          onTap: () {
            Get.toNamed(Routes.SETTINGS);
            Get.find<MainViewController>().closeEndDrawer();
          },
        ),
        _PageItemButton(
          icon: Icons.campaign_outlined,
          title: "행사 제보하기",
          onTap: () async {
            launchUrlString('https://www.dutyit.net/submit-event');
            Get.find<MainViewController>().closeEndDrawer();
          },
        ),
        _PageItemButton(
          icon: Icons.chat_bubble_outline,
          title: "피드백 남기기",
          onTap: () async {
            launchUrlString('https://forms.gle/YEUFTzspFMu6xoNW8');
            Get.find<MainViewController>().closeEndDrawer();
          },
        ),
      ],
    );
  }
}

class _PageItemButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _PageItemButton({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: TapScale(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                Icon(icon, size: 22, color: context.colors.text),
                const SizedBox(width: 14),
                Flexible(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
