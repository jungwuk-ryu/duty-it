// ignore_for_file: depend_on_referenced_packages

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/company/views/company_detail_view.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Api extends ApiClient {
  @override
  void onInit() {}

  @override
  Future<RequestResult<Company>> getCompanyDetail(int companyId) async =>
      RequestSuccess(_company);

  @override
  Future<RequestResult<JobPostingsResponse>> getJobPostings({
    String? cursor,
    required bool bookmarked,
    int size = 10,
    String field = 'CREATED_AT',
    required List<WorkRegion> workRegions,
    required List<JobEmploymentType> employmentTypes,
    String? searchKeyword,
    int? companyId,
    NearbyOrigin? origin,
    int? radiusKm,
  }) async => RequestSuccess(
    JobPostingsResponse(
      jobs: const [
        JobPosting(id: 1, title: '병동 간호사', companyId: 7, companyName: '한빛병원'),
      ],
      pageInfo: const CursorPageInfo(
        hasNext: false,
        nextCursor: null,
        pageSize: 10,
      ),
    ),
  );

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess([]);
}

class _Auth extends AuthService {
  @override
  // Starts no Firebase or social login.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => true;
}

const _company = Company(
  id: 7,
  name: '한빛병원',
  industry: '종합병원',
  employeeCount: 12345,
  bookmarkCount: 1234,
  activeJobPostingCount: 128,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const logEventChannel =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';

  // An opened page logs that it was seen.
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          logEventChannel,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
  });
  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(logEventChannel, null);
  });

  setUp(() {
    Get.testMode = true;
    final api = _Api();
    Get.put<ApiClient>(api);
    Get.put<AuthService>(_Auth());
    Get.put(
      CompanyService(
        api: () => api,
        currentUid: () => 'nurse-a',
        log: (_, _) {},
        showMessage: (_, {mainButton}) {},
      ),
    );
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    tester.view
      ..physicalSize = const Size(360, 2400)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const CompanyDetailView(company: _company),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets("a company's numbers stay whole in larger text", (tester) async {
    await open(tester, textScale: 2);

    for (final number in ['128건', '1,234명', '12,345명']) {
      final texts = tester.renderObjectList<RenderParagraph>(
        find.text(number, findRichText: true),
      );
      expect(texts, isNotEmpty);
      expect(texts.any((text) => text.didExceedMaxLines), isFalse);
    }
  });

  testWidgets('its buttons and facts are named in full in larger text', (
    tester,
  ) async {
    await open(tester, textScale: 2);

    for (final name in ['북마크', '새 공고 알림', '직원 수']) {
      final text = find.text(name, findRichText: true).first;
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse, reason: name);
      // On one line, which a line and a half would not be.
      final line = paragraph.getFullHeightForCaret(
        const TextPosition(offset: 0),
      );
      expect(paragraph.size.height, lessThan(line * 1.5), reason: name);
    }
  });

  testWidgets('its page fits the largest text', (tester) async {
    await open(tester, textScale: 3);

    expect(tester.takeException(), isNull);
    expect(findText('병동 간호사'), findsOneWidget);
  });
}
