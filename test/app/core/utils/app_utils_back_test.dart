import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/views/job_detail_view.dart';
import 'package:duty_it/app/modules/volunteer/views/volunteer_detail_view.dart';
import 'package:duty_it/app/modules/volunteer/views/volunteer_organization_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => false;
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AuthService>(_Auth());
  });
  tearDown(Get.reset);

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        // As in main.dart, where snackbars find an overlay above the navigator.
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        home: const Scaffold(body: Text('목록')),
        getPages: [
          GetPage(name: Routes.JOB_DETAIL, page: () => const JobDetailView()),
          GetPage(
            name: Routes.VOLUNTEER_DETAIL,
            page: () => const VolunteerDetailView(),
          ),
          GetPage(
            name: Routes.VOLUNTEER_ORGANIZATION,
            page: () => const VolunteerOrganizationView(),
          ),
        ],
      ),
    );
  }

  /// Lets the snackbar show for its time and slide away.
  Future<void> waitOutSnackbar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(GetSnackBar), findsNothing);
  }

  testWidgets('a page closes with its result while a message shows', (
    tester,
  ) async {
    await show(tester);
    int? result;
    Get.to<int>(() => const Scaffold(body: Text('필터')))
        ?.then((value) => result = value);
    await tester.pumpAndSettle();
    AppUtils.showSnackBar('불러오지 못했어요');
    await tester.pump(const Duration(seconds: 1));

    AppUtils.back(result: 7);
    await tester.pump(const Duration(milliseconds: 500));

    expect(result, 7);
    expect(find.text('목록'), findsOneWidget);
    expect(findText('불러오지 못했어요'), findsOneWidget);
    await waitOutSnackbar(tester);
  });

  testWidgets('the back button leaves the page while a message shows', (
    tester,
  ) async {
    await show(tester);
    Get.to<void>(
      () => const DuitDetailScaffold(
        title: Text('필터'),
        onBack: AppUtils.back,
        body: SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    AppUtils.showSnackBar('불러오지 못했어요');
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('뒤로 가기'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('목록'), findsOneWidget);
    await waitOutSnackbar(tester);
  });

  testWidgets('a message before the first screen holds back no later one', (
    tester,
  ) async {
    AppUtils.showSnackBar('페이지를 열 수 없어요');
    await show(tester);
    AppUtils.showSnackBar('저장했어요');
    await tester.pump(const Duration(seconds: 1));

    expect(findText('저장했어요'), findsOneWidget);
    await waitOutSnackbar(tester);
  });

  testWidgets('the first page stays', (tester) async {
    await show(tester);
    AppUtils.back();
    await tester.pumpAndSettle();
    expect(find.text('목록'), findsOneWidget);
  });

  for (final (route, message) in [
    (Routes.JOB_DETAIL, '채용 정보를 불러오지 못했습니다.'),
    (Routes.VOLUNTEER_DETAIL, '봉사 정보를 불러오지 못했어요.'),
    (Routes.VOLUNTEER_ORGANIZATION, '기관 정보를 불러오지 못했어요.'),
  ]) {
    testWidgets('$route opened with nothing to show closes and says why', (
      tester,
    ) async {
      await show(tester);
      Get.toNamed(route);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(find.text('목록'), findsOneWidget);
      expect(findText(message), findsOneWidget);
      await waitOutSnackbar(tester);
    });
  }
}
