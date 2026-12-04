import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:get/get.dart';

class DrawerAccoutSection extends StatelessWidget {
  MainViewController get controller => Get.find<MainViewController>();

  const DrawerAccoutSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "계정",
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.60,
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: controller.onAccountSettingButtonClicked,
            child: TapScale(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Icon(
                      Icons.account_circle_outlined,
                      size: 22,
                      color: context.colors.text,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Obx(
                        () => Text(
                          controller.getUserName(),
                          style: TextStyle(
                            color: context.colors.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: context.colors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
