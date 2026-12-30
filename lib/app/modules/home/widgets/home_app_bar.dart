import 'package:duty_it/app/modules/duty/widgets/duty_role_chip.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class HomeAppBar extends StatelessWidget {
  HomeViewController get controller => Get.find<HomeViewController>();

  const HomeAppBar({
    super.key,
    this.actionsOnly = false,
    this.section,
    this.middle,
  });
  final bool actionsOnly;
  final String? section;
  final Widget? middle;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isLoggedIn = Get.find<AuthService>().isLoggined();
      final hasNewNotification = controller.hasNewNotification;

      return DuitTopAppBar(
        actionsOnly: actionsOnly,
        section: section,
        // The duty space is a nurse's alone and has more to tell there.
        middle: section == null ? DutyRoleChip.current : middle,
        showNotifications: true,
        hasNewNotification: isLoggedIn && hasNewNotification,
        onNotificationsTap: () {
          if (!Get.find<AuthService>().isLoggined()) {
            Get.toNamed(Routes.LOGIN);
            return;
          }
          controller.openNotificationsPage();
        },
        onMenuTap: Get.find<MainViewController>().openEndDrawer,
      );
    });
  }
}
