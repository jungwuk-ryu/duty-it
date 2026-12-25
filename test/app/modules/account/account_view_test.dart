import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/account/controllers/account_view_controller.dart';
import 'package:duty_it/app/modules/account/views/account_view.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Auth extends AuthService {
  _Auth(this.profile);

  final AppUser? profile;

  @override
  // The fixture never authenticates or loads a real account.
  // ignore: must_call_super
  void onInit() {}

  @override
  AppUser? get appUser => profile;

  @override
  SocialProvider getLastUsedProvider() => SocialProvider.apple;
}

class _Account extends AccountViewController {
  @override
  Future<void> fetchUser() async {}
}

void main() {
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester, AppUser? profile) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Get.put<AuthService>(_Auth(profile));
    Get.put<AccountViewController>(_Account());
    await tester.pumpWidget(
      GetMaterialApp(theme: AppTheme.light, home: const AccountView()),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the header names the member, and sign-in names its service', (
    tester,
  ) async {
    await open(
      tester,
      const AppUser(id: 1, nickname: '듀잇', email: 'duit@example.test'),
    );
    expect(find.text('듀잇'), findsOneWidget);
    expect(find.text('duit@example.test'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('연결된 계정')),
      isSemantics(label: '연결된 계정\nApple'),
    );
    semantics.dispose();
    expect(find.text('회원 탈퇴'), findsOneWidget);
  });

  testWidgets('a profile that has not loaded shows no stand-in details', (
    tester,
  ) async {
    await open(tester, null);
    expect(find.text('프로필을 불러오지 못했어요'), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.textContaining('불러오지 못했어요 :('), findsNothing);
    expect(find.textContaining('@'), findsNothing);
  });

  testWidgets('an account the server sends without an address shows none', (
    tester,
  ) async {
    await open(tester, const AppUser(id: 1, nickname: '듀잇', email: ''));
    expect(find.text('듀잇'), findsOneWidget);
    expect(find.text(''), findsNothing);
  });
}
