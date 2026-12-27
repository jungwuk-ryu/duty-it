import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/login/controllers/login_view_controller.dart';
import 'package:duty_it/app/modules/login/views/login_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';

void main() {
  tearDown(closeDutySpace);

  Future<void> open(WidgetTester tester, Object? arguments) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(),
        getPages: [
          GetPage(
            name: Routes.LOGIN,
            page: () => const LoginView(),
            binding: BindingsBuilder.put(LoginViewController.new),
          ),
        ],
      ),
    );
    Get.toNamed(Routes.LOGIN, arguments: arguments);
    await tester.pumpAndSettle();
  }

  testWidgets('says why someone is asked to sign in again', (tester) async {
    await DutySpaceFixture.open(ids: 'D D E');
    await open(tester, SessionEnd.signedOutElsewhere);
    expect(find.text('다시 로그인해 주세요'), findsOneWidget);
    expect(
      find.text('다른 기기에서 이 기기를 로그아웃했어요. 근무표는 이 기기에 그대로 있어요.'),
      findsOneWidget,
    );
  });

  testWidgets('speaks of no roster where there is none', (tester) async {
    await DutySpaceFixture.open();
    await open(tester, SessionEnd.expired);
    expect(find.text('로그인이 끝났어요.'), findsOneWidget);
  });

  testWidgets('welcomes everyone else', (tester) async {
    await DutySpaceFixture.open(ids: 'D');
    await open(tester, null);
    expect(find.text('듀잇에 로그인하세요'), findsOneWidget);
    expect(find.textContaining('근무표'), findsNothing);
  });
}
