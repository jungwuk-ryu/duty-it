import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_filter_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

class _Api extends ApiClient {
  @override
  void onInit() {}

  final searches = <String?>[];
  late RequestResult<CompanyPage> Function() answer;

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess(const []);

  @override
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() async =>
      RequestSuccess(const []);

  @override
  Future<RequestResult<CompanyPage>> searchCompanies({
    String? keyword,
    int page = 0,
    int size = 20,
  }) async {
    searches.add(keyword);
    return answer();
  }
}

void main() {
  late _Api api;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    api = Get.put<ApiClient>(_Api()) as _Api;
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (_) => TextButton(
              onPressed: () => Get.to(
                () => const NotificationFilterView(),
                arguments: NotificationFilterMode.job,
                binding: BindingsBuilder(
                  () => Get.put<NotificationFilterController>(
                    NotificationFilterController(
                      currentUid: () => 'nurse-a',
                      requestPermission: () async => PermissionStatus.granted,
                    ),
                  ),
                ),
              ),
              child: const Text('알림 설정 열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('알림 설정 열기'));
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(
      find.widgetWithText(TextField, '이름으로 찾거나 북마크한 곳에서 골라 보세요.'),
      text,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  const failed = '병원·시설을 찾지 못했어요.\n연결 상태를 확인하고 다시 시도해 주세요.';

  testWidgets('a failed search says so and searches again on retry', (
    tester,
  ) async {
    api.answer = () => RequestFail(null);
    await open(tester);
    await search(tester, '세종');

    expect(api.searches, ['세종']);
    expect(find.text(failed), findsOneWidget);
    expect(find.text('찾는 병원·시설이 없어요. 이름의 일부만 입력해 보세요.'), findsNothing);

    api.answer = () => RequestSuccess(
      CompanyPage(
        companies: [const Company(id: 7, name: '세종병원')],
        hasNext: false,
        total: 1,
      ),
    );
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(api.searches, ['세종', '세종']);
    expect(find.text('세종병원'), findsOneWidget);
    expect(find.text(failed), findsNothing);
    await finish(tester);
  });

  testWidgets('a search with no match is not shown as a failure', (
    tester,
  ) async {
    api.answer = () => RequestFail(null);
    await open(tester);
    await search(tester, '세종');
    expect(find.text(failed), findsOneWidget);

    api.answer = () => RequestSuccess(
      const CompanyPage(companies: [], hasNext: false, total: 0),
    );
    await search(tester, '없는병원');

    expect(find.text(failed), findsNothing);
    expect(find.text('찾는 병원·시설이 없어요. 이름의 일부만 입력해 보세요.'), findsOneWidget);
    await finish(tester);
  });
}
