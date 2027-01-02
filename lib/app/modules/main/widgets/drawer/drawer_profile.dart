import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/settings/widgets/profile_monogram.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Who is signed in, which leads to their account, beside the button that
/// closes the menu. That is where the one that opened it was.
class DrawerProfile extends GetView<MainViewController> {
  const DrawerProfile({super.key});

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(child: SidebarPart(child: _account(context))),
      // The menu as a whole tells a screen reader how to close it.
      ExcludeSemantics(
        child: SidebarPart.glass(
          child: DuitAppBarActions(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: controller.closeEndDrawer,
                child: SizedBox.square(
                  dimension: DuitAppBarActions.buttonExtent,
                  child: Icon(
                    Icons.close_rounded,
                    size: 24,
                    color: context.colors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _account(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: controller.onAccountSettingButtonClicked,
        child: TapScale(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: DuitAppBarActions.extent,
            ),
            child: Obx(() {
              final name = controller.getUserName();
              final isSignedIn = Get.find<AuthService>().isLoggined();
              return Row(
                children: [
                  ProfileMonogram(name: isSignedIn ? name : null, size: 44),
                  const SizedBox(width: 12),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        name,
                        maxLines: 1,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.4,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 24,
                    color: colors.muted,
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}
