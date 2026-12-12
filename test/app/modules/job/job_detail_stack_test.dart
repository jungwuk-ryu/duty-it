// ignore_for_file: depend_on_referenced_packages

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/views/job_detail_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _GuestAuth extends AuthService {
  @override
  // The fixture needs a guest without production storage or providers.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => false;
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  final fetched = <int>[];

  @override
  Future<RequestResult<JobPosting>> getJobPostingDetail(int id) async {
    fetched.add(id);
    return RequestSuccess(JobPosting(id: id, title: '불러온 공고 $id'));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const analytics =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';
  late _Api api;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          analytics,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
  });
  tearDownAll(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(analytics, null),
  );
  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<AuthService>(_GuestAuth());
    api = Get.put<ApiClient>(_Api()) as _Api;
  });
  tearDown(Get.reset);

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        getPages: [
          GetPage(name: Routes.JOB_DETAIL, page: () => const JobDetailView()),
        ],
        home: const Scaffold(body: SizedBox()),
      ),
    );
  }

  Future<void> openJob(
    WidgetTester tester,
    int id, {
    bool loaded = false,
  }) async {
    Get.toNamed(
      Routes.JOB_DETAIL,
      arguments: {
        'jobRx': JobPosting(id: id, title: '공고 $id').obs,
        if (loaded) 'loaded': true,
      },
      preventDuplicates: false,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a posting opened over another posting shows its own', (
    tester,
  ) async {
    await start(tester);

    await openJob(tester, 1);
    expect(find.text('불러온 공고 1'), findsWidgets);

    await openJob(tester, 2);
    expect(find.text('불러온 공고 2'), findsWidgets);
    expect(find.text('불러온 공고 1'), findsNothing);
    expect(api.fetched, [1, 2]);

    Get.back();
    await tester.pumpAndSettle();
    expect(find.text('불러온 공고 1'), findsWidgets);
    expect(find.text('불러온 공고 2'), findsNothing);

    Get.back();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a posting a push already loaded is not asked for again', (
    tester,
  ) async {
    await start(tester);

    await openJob(tester, 3, loaded: true);

    expect(find.text('공고 3'), findsWidgets);
    expect(api.fetched, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
