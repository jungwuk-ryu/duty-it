import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/account_bottom_modal.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class AccountViewController extends GetxController {
  final AuthService _authService = Get.find<AuthService>();

  /// The service the member signs in with.
  SocialProvider get provider => _authService.getLastUsedProvider();

  /// The profile kept on screen while its account logs out or withdraws:
  /// the app restarts once that is done, and the screen goes with it as it
  /// was, rather than showing the profile gone just before.
  final Rxn<AppUser> _leavingUser = Rxn();

  AppUser? get _user => _leavingUser.value ?? _authService.appUser;

  // A member who rejoins can have the same Firebase UID and a new profile.
  (String?, int?) get _account =>
      (_authService.profileUid, _authService.appUser?.id);
  (String?, int?)? _editingAccount;

  @override
  void onInit() {
    super.onInit();

    fetchUser();
  }

  Future<void> fetchUser() async {
    await Get.find<ApiClient>().getCurrentUser();
  }

  /// Whether the server can tell which devices are signed in.
  bool get listsDevices => _authService.listsDevices;

  bool get _hasRoster => DutyStore.current?.hasDuties ?? false;

  /// Null until the profile loads.
  String? get nickname => _user?.nickname;

  /// The address of the signed-in account; null until the profile loads.
  String? get email => _user?.email;

  void onUserNameEditButtonClicked() {
    _editingAccount = _account;
    showDuitBottomSheet(
      context: Get.context!,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => AccountBottomModal(),
    );
  }

  /// Changes the nickname to [newName]. Returns why it could not, or null once
  /// it is done.
  Future<String?> changeNickname(String newName) async {
    final account = _editingAccount ?? _account;
    bool current() =>
        !isClosed && !_authService.isClosed && _account == account;
    const switched = '계정 정보가 변경됐어요. 닉네임 수정을 다시 열어 주세요.';
    if (!current()) return switched;
    final api = Get.find<ApiClient>();
    final checked = await api.isNicknameAvailable(newName);
    if (!current()) return switched;
    if (checked is RequestFail) {
      return checked.serverFail?.message ?? '이 닉네임은 사용할 수 없어요';
    }
    final changed = await api.updateCurrentUserNickname(newName);
    if (!current()) return switched;
    // One that failed may have gone through without its answer.
    unawaited(fetchUser());
    if (changed is RequestFail) {
      return changed.serverFail?.message ?? '닉네임을 변경하지 못했어요';
    }
    return null;
  }

  Future<void> logout() async {
    final account = _account;
    showDialog<void>(
      context: Get.context!,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => AccountDialog(
        title: '로그아웃할까요?',
        content: _hasRoster
            ? '이 기기로 알림이 오지 않아요. 근무표는 이 기기에 그대로 남아요.'
            : '로그아웃하면 이 기기로 알림이 오지 않아요.',
        actionText: '로그아웃',
        action: () => _leave(account, () async {
          await _authService.logout();
          AppUtils.resetApp();
          return true;
        }),
      ),
    );
  }

  /// Where 듀잇 플러스 goes on being paid for; null where it does not.
  String? get _paysAt =>
      switch (PlusService.current?.mine.value?.subscription) {
        PlusSubscription(autoRenews: true, :final store) => store.label,
        _ => null,
      };

  Future<void> withdraw() async {
    final account = _account;
    showDialog<void>(
      context: Get.context!,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (_) => AccountDialog(
        title: '정말 탈퇴할까요?',
        content: [
          '계정과 북마크, 알림 설정이 모두 사라지고 되돌릴 수 없어요.',
          if (_hasRoster) '근무표는 이 기기에만 남아요.',
          // The store knows nothing of the account that is gone.
          if (_paysAt case final store?) '듀잇 플러스는 $store에서 따로 해지해야 결제가 멈춰요.',
        ].join(' '),
        actionText: '탈퇴하기',
        action: () => _leave(account, () async {
          final success = await _authService.withdraw();
          if (success) AppUtils.resetApp();
          return success;
        }),
      ),
    );
  }

  /// Runs [change], which logs the account out of the app, with its profile
  /// kept on screen. One that does not go through lets the profile follow the
  /// account again.
  Future<bool> _leave(
    (String?, int?) account,
    Future<bool> Function() change,
  ) async {
    if (isClosed || _authService.isClosed) return false;
    if (account != _account) {
      AppUtils.back();
      AppUtils.showSnackBar('계정이 변경됐어요. 다시 확인해 주세요.');
      return false;
    }
    _leavingUser.value = _authService.appUser;
    var done = false;
    try {
      return done = await change();
    } catch (_) {
      AppUtils.showSnackBar('계정 변경을 완료하지 못했어요. 다시 시도해 주세요.');
      return false;
    } finally {
      if (!done) _leavingUser.value = null;
    }
  }
}
