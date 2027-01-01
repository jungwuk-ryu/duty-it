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
import '../../../helpers/plus_line.dart';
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
    PlusLine? plus,
  }) async {
    await DutySpaceFixture.open(
      ids: ids,
      plus: plus,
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

  testWidgets('leaving does not end what is paid for elsewhere', (
    tester,
  ) async {
    Future<void> leave(Map<String, Object?> subscription) async {
      final plus = PlusLine();
      plus.answers[PlusLine.minePath] = {
        ...PlusLine.paying,
        'subscription': {
          ...PlusLine.paying['subscription']! as Map<String, Object?>,
          ...subscription,
        },
      };
      await open(tester, plus: plus);
      await tester.tap(find.text('회원 탈퇴'));
      await tester.pumpAndSettle();
      expect(findTextContaining('되돌릴 수 없어요.'), findsOneWidget);
    }

    Future<void> close() async {
      await tester.pumpWidget(const SizedBox());
      closeDutySpace();
    }

    await leave({});
    expect(
      findTextContaining('듀잇 플러스는 앱스토어에서 따로 해지해야 결제가 멈춰요.'),
      findsOneWidget,
    );
    await close();
    await leave({'store': 'GOOGLE'});
    expect(findTextContaining('구글 플레이에서 따로 해지해야'), findsOneWidget);
    await close();
    // It ends by itself.
    await leave({'autoRenews': false});
    expect(findTextContaining('플러스'), findsNothing);
    await close();
    await leave({'store': 'GIFT'});
    expect(findTextContaining('플러스'), findsNothing);
  });

  testWidgets('lists the devices once the server can', (tester) async {
    await open(tester, listsDevices: true);
    expect(find.text('로그인한 기기'), findsOneWidget);
    expect(find.text('iPhone 17e'), findsOneWidget);
  });
}
