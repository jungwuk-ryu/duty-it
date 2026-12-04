import 'dart:io';

import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../../helpers/fake_firebase_auth.dart';

class _Analytics extends Fake implements FirebaseAnalytics {
  final searches = <String>[];

  @override
  Future<void> logSearch({
    required String searchTerm,
    int? numberOfNights,
    int? numberOfRooms,
    int? numberOfPassengers,
    String? origin,
    String? destination,
    String? startDate,
    String? endDate,
    String? travelClass,
    Map<String, Object>? parameters,
    AnalyticsCallOptions? callOptions,
  }) async => searches.add(searchTerm);
}

class _Auth extends AuthService {
  @override
  // The search fixture does not start Firebase or social login providers.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => true;
}

class _EventFilters extends SearchFilterService {
  @override
  // Keep filters in memory; production controller listeners remain enabled.
  // ignore: must_call_super
  void onInit() {}
}

class _JobFilters extends JobFilterService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

// Run each production onInit, intercepting only network refreshes/notifications.
mixin _SearchRequests {
  RxString get searchQuery;
  final requests = <String>[];

  Future<void> fetchNextPage({bool clearPage = false}) async {
    requests.add(searchQuery.value);
  }

  Future<void> refreshCurrent() => fetchNextPage(clearPage: true);

  Future<void> checkNewNotification() async {}
}

class _Events extends HomeViewController with _SearchRequests {
  _Events(_Analytics analytics, FakeFirebaseAuth auth)
    : super(analytics: analytics, auth: auth);
}

class _Jobs extends JobViewController with _SearchRequests {
  _Jobs(this.analytics, FakeFirebaseAuth auth) : super(auth: auth);
  @override
  final FirebaseAnalytics analytics;
}

class _Bookmarks extends BookmarkViewController with _SearchRequests {
  _Bookmarks(this.analytics);
  @override
  final FirebaseAnalytics analytics;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  final directory = Directory.systemTemp.createTempSync('duit-search-focus-');
  late FakeFirebaseAuth firebaseAuth;
  late _Analytics analytics;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (_) async => directory.path);
    await GetStorage.init(AppSettingsService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await GetStorage(AppSettingsService.storageBoxName).erase();
    Get.put(AppSettingsService());
    Get.put<AuthService>(_Auth());
    Get.put<SearchFilterService>(_EventFilters());
    Get.put<JobFilterService>(_JobFilters());
    firebaseAuth = FakeFirebaseAuth();
    analytics = _Analytics();
  });

  tearDown(() async {
    Get.reset();
    await firebaseAuth.changes.close();
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
  });

  testWidgets('jobs reload their postings when an account signs in', (
    tester,
  ) async {
    final probe = Get.put<JobViewController>(
      _Jobs(analytics, firebaseAuth),
    ) as _SearchRequests;
    await tester.pump();
    probe.requests.clear(); // Ignore the normal initial page load.

    // A guest's postings carry no bookmarks, so the account reloads them.
    firebaseAuth.signInAs('A');
    expect(probe.requests, hasLength(1));
    firebaseAuth.signInAs('A');
    expect(probe.requests, hasLength(1));
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final page in ['events', 'jobs', 'bookmarks']) {
      testWidgets('$page only refreshes for changed search text on $platform', (
        tester,
      ) async {
        final (
          _SearchRequests probe,
          TextEditingController text,
        ) = switch (page) {
          'events' => (() {
            final controller = Get.put<HomeViewController>(
              _Events(analytics, firebaseAuth),
            );
            return (
              controller as _SearchRequests,
              controller.searchTextEditingController,
            );
          })(),
          'jobs' => (() {
            final controller = Get.put<JobViewController>(
              _Jobs(analytics, firebaseAuth),
            );
            return (
              controller as _SearchRequests,
              controller.searchTextEditingController,
            );
          })(),
          _ => (() {
            final controller = Get.put<BookmarkViewController>(
              _Bookmarks(analytics),
            );
            return (
              controller as _SearchRequests,
              controller.searchTextEditingController,
            );
          })(),
        };
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: Scaffold(
              body: Column(
                children: [
                  HomeSearchBar(controller: text),
                  TextButton(
                    onPressed: () =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                    child: const Text('포커스 해제'),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
        probe.requests.clear(); // Ignore the normal initial page load.

        await tester.tap(find.byType(TextField));
        await tester.pump(const Duration(milliseconds: 600));
        expect(probe.requests, isEmpty);
        expect(analytics.searches, isEmpty);

        // Keyboard metrics, selection and composition are not a search change.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        text.value = text.value.copyWith(
          selection: const TextSelection.collapsed(offset: 0),
          composing: const TextRange(start: 0, end: 0),
        );
        await tester.pump(const Duration(milliseconds: 600));
        expect(probe.requests, isEmpty);
        tester.view.viewInsets = FakeViewPadding.zero;

        await tester.enterText(find.byType(TextField), '의료');
        await tester.pump(const Duration(milliseconds: 250));
        await tester.enterText(find.byType(TextField), '의료봉사');
        await tester.pump(const Duration(milliseconds: 499));
        expect(probe.requests, isEmpty);
        await tester.pump(const Duration(milliseconds: 1));
        expect(probe.requests, ['의료봉사']);
        expect(analytics.searches, ['의료봉사']);

        text.value = text.value.copyWith(
          selection: const TextSelection.collapsed(offset: 1),
          composing: const TextRange(start: 0, end: 2),
        );
        await tester.tap(find.text('포커스 해제'));
        await tester.pump();
        await tester.tap(find.byType(TextField));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.enterText(find.byType(TextField), ' 의료봉사 ');
        await tester.pump(const Duration(milliseconds: 600));
        expect(probe.requests, ['의료봉사']);
        expect(analytics.searches, ['의료봉사']);

        await tester.tap(find.byTooltip('검색어 지우기'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(probe.requests, ['의료봉사', '']);
        expect(analytics.searches, ['의료봉사', '']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
