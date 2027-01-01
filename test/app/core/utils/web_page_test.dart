import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/events_first_page_error_indicator.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/fake_url_launcher.dart';
import '../../../helpers/shown_text.dart';

class _Analytics extends Fake implements FirebaseAnalytics {}

class _Home extends HomeViewController {
  _Home() : super(analytics: _Analytics(), auth: FakeFirebaseAuth());
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Main extends GetxController implements MainViewController {
  @override
  void closeEndDrawer() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const message = '페이지를 열 수 없어요. 잠시 후 다시 시도해 주세요';
  late FakeUrlLauncher phone;

  setUp(() {
    Get.testMode = true;
    Get.put<MainViewController>(_Main());
    phone = FakeUrlLauncher.install();
  });
  tearDown(Get.reset);

  for (final (name, url, Widget Function() page) in [
    (
      '서비스 상태 확인',
      'https://status.dutyit.net',
      () => EventsFirstPageErrorIndicator(controller: _Home()),
    ),
    (
      '행사 제보하기',
      'https://www.dutyit.net/submit-event',
      () => const DrawerCategorySection(),
    ),
    (
      '피드백 남기기',
      'https://forms.gle/YEUFTzspFMu6xoNW8',
      () => const DrawerCategorySection(),
    ),
  ]) {
    testWidgets('$name opens its page, or says that it did not', (
      tester,
    ) async {
      await tester.pumpWidget(
        GetMaterialApp(
          // As in main.dart, where snackbars find an overlay above the
          // navigator.
          builder: (_, child) =>
              Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
          home: Scaffold(body: page()),
        ),
      );
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(phone.launches.single.url, url);
      expect(findText(message), findsNothing);

      phone.throws = true;
      await tester.tap(find.text(name));
      await tester.pump(const Duration(seconds: 1));
      expect(findText(message), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(findText(message), findsNothing);
    });
  }
}
