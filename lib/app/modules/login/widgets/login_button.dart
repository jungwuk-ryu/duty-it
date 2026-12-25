import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// What a [LoginButton] shows: its label, progress, or a finished check.
enum LoginButtonState { idle, loading, done }

class LoginButton extends StatelessWidget {
  final String iconPath;
  final String providerName;
  final VoidCallback onTap;
  final LoginButtonState state;

  /// False while another provider signs in: the button fades back and
  /// ignores taps.
  final bool enabled;
  final Color? buttonColor;
  final Color? borderColor;

  const LoginButton({
    super.key,
    required this.iconPath,
    required this.providerName,
    required this.onTap,
    this.state = LoginButtonState.idle,
    this.enabled = true,
    this.buttonColor,
    this.borderColor,
  });

  static const _morph = Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) {
    final background = buttonColor ?? AppColors.white;
    final foreground = background.computeLuminance() > 0.5
        ? AppColors.black
        : AppColors.white;
    final border = borderColor;
    final dots = Lottie.asset(
      Assets.lottie.loadingDots,
      fit: BoxFit.contain,
      repeat: true,
    );
    final icon = Image.asset(
      iconPath,
      width: 20,
      height: 20,
      fit: BoxFit.contain,
    );

    return AnimatedOpacity(
      opacity: enabled ? 1 : .4,
      duration: _morph,
      curve: Curves.easeOut,
      child: IgnorePointer(
        ignoring: !enabled || state != LoginButtonState.idle,
        child: TapScale(
          child: Material(
            color: background,
            shape: StadiumBorder(
              side: border == null
                  ? BorderSide.none
                  : BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                width: double.infinity,
                height: math.max(
                  54,
                  MediaQuery.textScalerOf(context).scale(16) * 1.5 + 8,
                ),
                child: Semantics(
                  liveRegion: state != LoginButtonState.idle,
                  label: switch (state) {
                    LoginButtonState.idle => null,
                    LoginButtonState.loading => '$providerName로 로그인하는 중',
                    LoginButtonState.done => '로그인했어요',
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    // The label melts into progress, then into a check.
                    child: AnimatedSwitcher(
                      duration: _morph,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween(begin: .8, end: 1.0).animate(animation),
                          child: child,
                        ),
                      ),
                      child: switch (state) {
                        LoginButtonState.idle => Row(
                          key: const ValueKey(LoginButtonState.idle),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            icon,
                            const SizedBox(width: 10),
                            // Smaller, rather than cut, where larger text
                            // does not fit.
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  "$providerName로 계속하기",
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        LoginButtonState.loading => Row(
                          key: const ValueKey(LoginButtonState.loading),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            icon,
                            const SizedBox(width: 10),
                            // The brand-red dots fade into a dark button, so
                            // there they take the label's color instead.
                            if (foreground == AppColors.white)
                              ColorFiltered(
                                colorFilter: const ColorFilter.mode(
                                  AppColors.white,
                                  BlendMode.srcIn,
                                ),
                                child: dots,
                              )
                            else
                              dots,
                          ],
                        ),
                        LoginButtonState.done => Icon(
                          Icons.check_rounded,
                          key: const ValueKey(LoginButtonState.done),
                          size: 26,
                          color: foreground,
                        ),
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
