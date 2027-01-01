import 'dart:async';

import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/account/controllers/account_view_controller.dart';
import 'package:duty_it/app/modules/account/views/account_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

const _profile = AppUser(id: 1, nickname: '듀잇', email: 'duit@example.test');
const _missing = '불러오지 못했어요 :(';

class _Auth extends AuthService {
  final user = Rxn<AppUser>(_profile);
  var requests = 0;

  @override
  String? profileUid = 'A';

  /// Ends logging out or withdrawing: true once the account is gone.
  final leaving = Completer<bool>();

  @override
  // The fixture never authenticates or modifies a real account.
  // ignore: must_call_super
  void onInit() {}

  @override
  AppUser? get appUser => isClosed ? null : user.value;

  @override
  SocialProvider getLastUsedProvider() => SocialProvider.google;

  @override
  Future<void> logout() {
    requests++;
    return leaving.future;
  }

  @override
  Future<bool> withdraw() {
    requests++;
    return leaving.future;
  }
}

class _Account extends AccountViewController {
  @override
  Future<void> fetchUser() async {}
}

void main() {
  late _Auth auth;

  tearDown(Get.reset);

  Future<void> open(
    WidgetTester tester,
    String row,
    String action, {
    bool switchAccount = false,
    bool replaceMembership = false,
  }) async {
    // Made in the test's own time, so that finishing it resolves as the test
    // pumps.
    Get.put<AuthService>(auth = _Auth());
    Get.put<AccountViewController>(_Account());
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        initialRoute: Routes.ACCOUNT,
        getPages: [
          GetPage(name: Routes.ACCOUNT, page: () => const AccountView()),
          GetPage(
            name: Routes.SPLASH,
            page: () => const Scaffold(body: Text('스플래시')),
          ),
        ],
      ),
    );
    // Withdrawal sits at the foot of the page, below the fold here.
    await tester.ensureVisible(find.text(row));
    await tester.pumpAndSettle();
    await tester.tap(find.text(row));
    await tester.pumpAndSettle();
    if (switchAccount || replaceMembership) {
      if (switchAccount) auth.profileUid = 'B';
      auth.user.value = const AppUser(id: 2, nickname: '다른 계정');
      await tester.pump();
    }
    await tester.tap(find.widgetWithText(AppNormalButton, action));
    await tester.pump();
  }

  testWidgets('a new member on the same UID needs a new confirmation', (
    tester,
  ) async {
    await open(tester, '회원 탈퇴', '탈퇴하기', replaceMembership: true);
    expect(auth.requests, 0);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('다른 계정'), findsOneWidget);
    expect(find.text('취소'), findsNothing);
  });

  for (final (row, action) in [('로그아웃', '로그아웃'), ('회원 탈퇴', '탈퇴하기')]) {
    testWidgets('$row cannot be confirmed for a different account', (
      tester,
    ) async {
      await open(tester, row, action, switchAccount: true);
      expect(auth.requests, 0);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('다른 계정'), findsOneWidget);
      expect(find.text('취소'), findsNothing);
    });

    testWidgets('$row keeps the profile on screen until the app restarts', (
      tester,
    ) async {
      await open(tester, row, action);
      // The account signs out before the rest of it is done.
      auth.user.value = null;
      await tester.pump();
      expect(find.text('듀잇'), findsOneWidget);
      expect(find.text('duit@example.test'), findsOneWidget);

      auth.leaving.complete(true);
      for (var frame = 0; frame < 60; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.text(_missing), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(find.text('스플래시'), findsOneWidget);
    });
  }

  testWidgets('a withdrawal that fails lets the screen follow the account', (
    tester,
  ) async {
    await open(tester, '회원 탈퇴', '탈퇴하기');
    auth.leaving.complete(false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();

    auth.user.value = _profile.copyWith(nickname: '새 이름');
    await tester.pump();
    expect(find.text('새 이름'), findsOneWidget);
  });
}
