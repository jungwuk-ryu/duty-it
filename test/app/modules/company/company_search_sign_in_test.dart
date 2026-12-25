// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/company/controllers/company_search_controller.dart';
import 'package:duty_it/app/modules/company/views/company_search_view.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

class _Auth extends AuthService {
  @override
  // The fixture needs no production storage or providers.
  // ignore: must_call_super
  void onInit() {}

  bool signedIn = false;

  @override
  bool isLoggined() => signedIn;
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  /// The account's bookmarks, as the server keeps them.
  final bookmarks = <int>{2};

  @override
  Future<RequestResult<bool>> toggleCompanyBookmark(int companyId) async {
    final now = !bookmarks.contains(companyId);
    if (now) {
      bookmarks.add(companyId);
    } else {
      bookmarks.remove(companyId);
    }
    return RequestSuccess(now);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess(const []);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const analytics =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';
  late _Auth auth;
  late _Api api;
  final searches = <String?>[];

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
    searches.clear();
    auth = Get.put<AuthService>(_Auth()) as _Auth;
    api = Get.put<ApiClient>(_Api()) as _Api;
    Get.put(
      CompanyService(
        currentUid: () => auth.signedIn ? 'nurse-a' : null,
        openLogin: () => Get.to<void>(() => const Scaffold(body: Text('로그인'))),
        log: (_, _) {},
        showMessage: (_, {mainButton}) {},
        requestPermission: () async => PermissionStatus.granted,
      ),
      permanent: true,
    );
  });
  tearDown(Get.reset);

  /// The server tells a guest of no bookmarks, and an account of its own.
  Future<RequestResult<CompanyPage>> search({
    String? keyword,
    int page = 0,
    int size = 20,
  }) async {
    searches.add(keyword);
    return RequestSuccess(
      CompanyPage(
        companies: [
          for (final id in [1, 2])
            Company(
              id: id,
              name: '회사 $id',
              isBookmarked: auth.signedIn && api.bookmarks.contains(id),
            ),
        ],
        hasNext: false,
        total: 2,
      ),
    );
  }

  Finder bookmarkOf(int companyId, {required bool saved}) => find.descendant(
    of: find.byKey(ValueKey(companyId)),
    matching: find.byTooltip(saved ? '회사 북마크 해제' : '회사 북마크'),
  );

  testWidgets('a guest who signs in from the search sees the account’s '
      'bookmarks', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox()),
      ),
    );
    unawaited(
      Get.to<void>(
        () => const CompanySearchView(),
        binding: BindingsBuilder(
          () => Get.put<CompanySearchController>(
            CompanySearchController(search: search),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(searches, [null]);
    expect(bookmarkOf(2, saved: false), findsOneWidget);

    // Bookmarking as a guest asks to sign in first.
    await tester.tap(bookmarkOf(2, saved: false));
    await tester.pumpAndSettle();
    expect(find.text('로그인'), findsOneWidget);
    auth.signedIn = true;
    Get.back<void>();
    await tester.pumpAndSettle();

    // The list is the account's now: the company it bookmarked shows so,
    // and a tap takes that bookmark away knowingly.
    expect(searches, [null, null]);
    expect(bookmarkOf(2, saved: true), findsOneWidget);
    expect(bookmarkOf(1, saved: false), findsOneWidget);
    expect(api.bookmarks, {2});
  });
}
