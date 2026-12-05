import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

const _signedOut = '로그인 해주세요';

/// The signed-in account, which the splash sets up anew.
class _Session extends GetxService {
  final user = RxnString('듀잇');
}

/// A controller of the home screen only, like the drawer's.
class _Home extends GetxController {
  String get name => Get.find<_Session>().user.value ?? _signedOut;
}

void main() {
  tearDown(Get.reset);

  testWidgets(
    'a reset clears the session only once the splash covers its screens',
    (tester) async {
      final old = Get.put(_Session(), permanent: true);
      bool? oldSessionAtSplash;
      Object? splashArguments;
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: Routes.MAIN,
          getPages: [
            GetPage(
              name: Routes.MAIN,
              page: () =>
                  Scaffold(body: Obx(() => Text(Get.find<_Home>().name))),
              binding: BindingsBuilder.put(_Home.new),
            ),
            GetPage(
              name: Routes.SPLASH,
              page: () => const Scaffold(body: Text('스플래시')),
              binding: BindingsBuilder(() {
                oldSessionAtSplash =
                    Get.isRegistered<_Home>() || Get.isRegistered<_Session>();
                splashArguments = Get.arguments;
                Get.put(_Session(), permanent: true);
              }),
            ),
          ],
        ),
      );
      expect(find.text('듀잇'), findsOneWidget);

      // Logging out redraws the home screen just as the app starts over.
      old.user.value = null;
      AppUtils.resetApp(arguments: 'logout');
      for (var frame = 0; frame < 40; frame++) {
        if (frame == 5) {
          // The splash is still coming in over the home screen.
          expect(find.text(_signedOut), findsOneWidget);
          expect(find.text('스플래시'), findsOneWidget);
          // Something the old session had started ends meanwhile.
          old.user.value = '다른 계정';
        }
        if (frame == 6) {
          // The home screen redraws from the session it still has.
          expect(find.text('다른 계정'), findsOneWidget);
        }
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: 'frame $frame');
      }
      await tester.pumpAndSettle();

      expect(find.text('스플래시'), findsOneWidget);
      expect(find.text('다른 계정'), findsNothing);
      expect(Get.currentRoute, Routes.SPLASH);
      expect(oldSessionAtSplash, isFalse);
      expect(splashArguments, 'logout');
      expect(old.isClosed, isTrue);
      expect(Get.find<_Session>(), isNot(same(old)));
    },
  );
}
