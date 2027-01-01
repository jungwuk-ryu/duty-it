import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/account/widgets/signed_in_devices.dart';
import 'package:duty_it/app/modules/settings/widgets/profile_monogram.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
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
  // Found once: the screen stays up while logging out resets the app.
  late final AccountViewController controller;

  @override
  void initState() {
    super.initState();
    controller = Get.find<AccountViewController>();
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: '계정 설정',
      footer: _WithdrawButton(onPressed: controller.withdraw),
      children: [
        Obx(
          () => _AccountHeader(
            nickname: controller.nickname,
            email: controller.email,
          ),
        ),
        const SizedBox(height: 36),
        SettingsGroup(
          title: '프로필',
          children: [
            SettingsTile(
              icon: Icons.edit_outlined,
              title: '닉네임 변경',
              trailing: const SettingsChevron(),
              onTap: controller.onUserNameEditButtonClicked,
            ),
          ],
        ),
        const SizedBox(height: 32),
        SettingsGroup(
          title: '로그인',
          children: [
            MergeSemantics(
              child: SettingsTile(
                icon: Icons.link_rounded,
                title: '연결된 계정',
                trailing: _ProviderBadge(controller.provider),
              ),
            ),
            SettingsTile(
              icon: Icons.logout_rounded,
              title: '로그아웃',
              onTap: controller.logout,
            ),
          ],
        ),
        if (controller.listsDevices) ...[
          const SizedBox(height: 32),
          const SignedInDevices(),
        ],
      ],
    );
  }
}

/// The member's monogram, nickname and account address, centred over the
/// page's glow.
class _AccountHeader extends StatelessWidget {
  const _AccountHeader({this.nickname, this.email});

  final String? nickname;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = nickname?.trim();
    final hasName = name != null && name.isNotEmpty;
    // Some sign-ins share no address and the server sends it blank.
    final email = this.email?.trim();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          ProfileMonogram(name: name, size: 80),
          const SizedBox(height: 18),
          Text(
            hasName ? name : '프로필을 불러오지 못했어요',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: hasName ? colors.text : colors.muted,
              fontSize: hasName ? 22 : 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              height: 1.35,
            ),
          ),
          if (email != null && email.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              email,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.muted,
                fontSize: 14,
                fontWeight: FontWeight.w400,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The sign-in service's logo and name, as on the login buttons.
class _ProviderBadge extends StatelessWidget {
  const _ProviderBadge(this.provider);

  static const _logoSize = 18.0;

  final SocialProvider provider;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final logo = switch (provider) {
      SocialProvider.google => Image.asset(
        Assets.icons.google.path,
        width: _logoSize,
        height: _logoSize,
        excludeFromSemantics: true,
      ),
      SocialProvider.apple => Image.asset(
        dark ? Assets.icons.appleWhite.path : Assets.icons.apple.path,
        height: _logoSize,
        excludeFromSemantics: true,
      ),
      // Kakao's symbol is drawn on its yellow, which keeps it visible on a
      // dark card.
      SocialProvider.kakao => Container(
        width: _logoSize + 2,
        height: _logoSize + 2,
        padding: const EdgeInsets.all(4.5),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE500),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Image.asset(Assets.icons.kakao.path, excludeFromSemantics: true),
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        logo,
        const SizedBox(width: 7),
        Text(
          provider.displayName,
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.40,
          ),
        ),
      ],
    );
  }
}

/// Withdrawal, kept quiet at the foot of the page, away from everyday rows.
class _WithdrawButton extends StatelessWidget {
  const _WithdrawButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: context.colors.muted,
      ),
      onPressed: onPressed,
      child: const Text('회원 탈퇴'),
    );
  }
}
