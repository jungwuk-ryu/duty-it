import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/modules/account/controllers/account_view_controller.dart';
import 'package:duty_it/app/modules/account/views/account_view.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

class _Auth extends AuthService {
  _Auth({required this.listsDevices});

  @override
  // The fixture never authenticates or loads a real account.
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: overridden_fields
  bool listsDevices;

  @override
  AppUser? get appUser => const AppUser(id: 1, nickname: '듀잇');

  @override
  String? get profileUid => 'A';

  @override
  SocialProvider getLastUsedProvider() => SocialProvider.apple;
}

class _Account extends AccountViewController {
  @override
  Future<void> fetchUser() async {}
}

void main() {
  tearDown(closeDutySpace);

  Future<void> open(
    WidgetTester tester, {
    String ids = '',
    bool listsDevices = false,
  }) async {
    await DutySpaceFixture.open(
      ids: ids,
      account: (now) => FakeDutyApi(now: now)
        ..devices = [
          SignedInDevice(
            id: 1,
            name: 'iPhone 17e',
            isTablet: false,
            isCurrent: true,
            openedAt: dutyTime('2026-12-08 11:00'),
          ),
        ],
    );
    Get.delete<AuthService>(force: true);
    Get
      ..put<AuthService>(_Auth(listsDevices: listsDevices))
      ..put<AccountViewController>(_Account());
    await pumpDutyPage(
      tester,
      const AccountView(),
      size: const Size(390, 1400),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
  }

  testWidgets('leaving says that the roster stays on the phone', (
    tester,
  ) async {
    await open(tester, ids: 'D D E');
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(findText('이 기기로 알림이 오지 않아요. 근무표는 이 기기에 그대로 남아요.'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('회원 탈퇴'));
    await tester.pumpAndSettle();
    expect(findTextContaining('근무표는 이 기기에만 남아요.'), findsOneWidget);
  });

  testWidgets('leaving speaks of no roster where there is none', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(findText('로그아웃하면 이 기기로 알림이 오지 않아요.'), findsOneWidget);
    expect(find.text('로그인한 기기'), findsNothing);
  });

  testWidgets('lists the devices once the server can', (tester) async {
    await open(tester, listsDevices: true);
    expect(find.text('로그인한 기기'), findsOneWidget);
    expect(find.text('iPhone 17e'), findsOneWidget);
  });
}
