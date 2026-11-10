import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/account/widgets/account_view_item_text.dart';
import 'package:duty_it/app/modules/account/widgets/account_view_item_title.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

import 'package:get/get.dart';

import '../controllers/account_view_controller.dart';

class AccountView extends StatefulWidget {
  const AccountView({super.key});

  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  late final AccountViewController controller;

  @override
  void initState() {
    super.initState();
    controller = Get.find<AccountViewController>();
  }

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: const Text('계정 설정'),
      onBack: Get.back,
      body: DisplayFeatureSubScreen(
        child: SafeArea(
          top: false,
          minimum: EdgeInsets.only(
            left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
            right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
          ),
          child: AdaptiveContent(
            maxWidth: 720,
            avoidFold: false,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AccountViewItemTitle("닉네임"),
                        SizedBox(height: 8),
                        Row(
                          children: [
                            Obx(
                              () =>
                                  AccountViewItemText(controller.getUserName()),
                            ),
                            GestureDetector(
                              onTap: () =>
                                  controller.onUserNameEditButtonClicked(),
                              child: AppAssetIcon(
                                asset: Assets.icons.pen.path,
                                width: 24,
                                height: 24,
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: 42),

                        AccountViewItemTitle(
                          "연결된 ${controller.providerName} 계정",
                        ),
                        SizedBox(height: 8),
                        Obx(
                          () => AccountViewItemText(controller.getAccountId()),
                        ),

                        SizedBox(height: 32),
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () => controller.logout(),
                          child: AccountViewItemText(
                            "로그아웃",
                            color: context.colors.muted,
                          ),
                        ),

                        SizedBox(height: 16),
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () => controller.withdraw(),
                          child: AccountViewItemText(
                            "회원 탈퇴",
                            color: context.colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
