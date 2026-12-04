import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/account_bottom_modal.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class AccountViewController extends GetxController {
  final AuthService _authService = Get.find<AuthService>();
  String get providerName => _authService.getLastUsedProvider().displayName;

  @override
  void onInit() {
    super.onInit();

    fetchUser();
  }

  Future<void> fetchUser() async {
    await Get.find<ApiClient>().getCurrentUser();
  }

  String getUserName() {
    return _authService.appUser?.nickname ?? '불러오지 못했어요 :(';
  }

  void onUserNameEditButtonClicked() {
    showDuitBottomSheet(
      context: Get.context!,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => AccountBottomModal(),
    );
  }

  Future<bool> setUserName(String newName) async {
    var result = await Get.find<ApiClient>().updateCurrentUserNickname(
      newName.trim(),
    );
    return result is RequestSuccess;
  }

  Future<bool> isNicknameAvailable(String nickname) async {
    return await Get.find<ApiClient>().isNicknameAvailable(nickname)
        is RequestSuccess;
  }

  String getAccountId() {
    return _authService.appUser?.email ?? '불러오지 못했어요 :(';
  }

  Future<void> logout() async {
    showDialog<void>(
      context: Get.context!,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => AccountDialog(
        title: '로그아웃할까요?',
        content: '로그아웃하면 이 기기로 알림이 오지 않아요.',
        actionText: '로그아웃',
        action: () async {
          await _authService.logout();
          AppUtils.resetApp();
          return true;
        },
      ),
    );
  }

  Future<void> withdraw() async {
    showDialog<void>(
      context: Get.context!,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => AccountDialog(
        title: '정말 탈퇴할까요?',
        content: '계정과 북마크, 알림 설정이 모두 사라지고 되돌릴 수 없어요.',
        actionText: '탈퇴하기',
        action: () async {
          final success = await _authService.withdraw();
          if (success) AppUtils.resetApp();
          return success;
        },
      ),
    );
  }
}
