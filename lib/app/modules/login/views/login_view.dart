import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/login/widgets/login_button.dart';
import 'package:duty_it/app/modules/splash/views/splash_view.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/fluid_route_transition.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/login_view_controller.dart';

class LoginView extends GetView<LoginViewController> {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DuitDetailScaffold(
      title: const SizedBox.shrink(),
      onBack: controller.close,
      body: DisplayFeatureSubScreen(
        child: SafeArea(
          top: false,
          minimum: EdgeInsets.only(
            left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
            right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
          ),
          child: AdaptiveContent(
            maxWidth: 440,
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // The heading and the buttons it explains stay one
                        // group, set a little above center.
                        const Spacer(flex: 2),
                        FluidEntrance(
                          order: 0,
                          child: Hero(
                            tag: SplashView.heroKey,
                            child: Image.asset(
                              Assets.icons.logo.path,
                              width: 40,
                              height: 40,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        FluidEntrance(
                          order: 1,
                          child: Semantics(
                            header: true,
                            child: Text(
                              controller.reason == null
                                  ? '듀잇에 로그인하세요'
                                  : '다시 로그인해 주세요',
                              style: TextStyle(
                                color: context.colors.text,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FluidEntrance(
                          order: 2,
                          child: Text(
                            controller.reason ??
                                '관심 있는 간호 행사와 봉사, 채용 소식을 놓치지 마세요.',
                            style: TextStyle(
                              color: context.colors.muted,
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 36),
                        FluidEntrance(
                          order: 3,
                          child: _ProviderButton(
                            provider: SocialProvider.google,
                            iconPath: Assets.icons.google.path,
                            buttonColor: dark
                                ? const Color(0xFF131314)
                                : AppColors.white,
                            borderColor: dark
                                ? const Color(0xFF8E918F)
                                : context.colors.border,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FluidEntrance(
                          order: 4,
                          // The Apple button inverts so it stays distinct
                          // from a dark background.
                          child: _ProviderButton(
                            provider: SocialProvider.apple,
                            iconPath: dark
                                ? Assets.icons.apple.path
                                : Assets.icons.appleWhite.path,
                            buttonColor: dark ? AppColors.white : Colors.black,
                          ),
                        ),
                        const SizedBox(height: 20),
                        FluidEntrance(
                          order: 5,
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              '계속하면 듀잇의 이용약관 및 개인정보 처리방침에 동의하게 됩니다.',
                              style: TextStyle(
                                color: context.colors.muted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const Spacer(flex: 3),
                      ],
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

/// A provider's button, following the controller's login progress.
class _ProviderButton extends GetView<LoginViewController> {
  const _ProviderButton({
    required this.provider,
    required this.iconPath,
    required this.buttonColor,
    this.borderColor,
  });

  final SocialProvider provider;
  final String iconPath;
  final Color buttonColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final active = controller.activeProvider;
      return LoginButton(
        iconPath: iconPath,
        providerName: provider.displayName,
        buttonColor: buttonColor,
        borderColor: borderColor,
        enabled: active == null || active == provider,
        state: active != provider
            ? LoginButtonState.idle
            : controller.succeeded
            ? LoginButtonState.done
            : LoginButtonState.loading,
        onTap: () => controller.onLoginButtonTap(provider),
      );
    });
  }
}
