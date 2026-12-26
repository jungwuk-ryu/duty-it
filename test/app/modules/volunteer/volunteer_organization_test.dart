import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_organization_controller.dart';
import 'package:duty_it/app/modules/volunteer/views/volunteer_organization_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../helpers/fake_volunteer_server.dart';
import '../../../helpers/shown_text.dart';

class _Auth extends AuthService {
  _Auth(this.signedIn);

  final bool signedIn;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => signedIn;
}

/// The feed's filter, without the storage it keeps it in.
class _Filter extends VolunteerFilterService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  final operations = <String>[];
  final created = <NotificationSubscriptionDraft>[];
  List<NotificationSubscription> saved = [];

  /// The alert the server has for the organization.
  int? alert;

  /// Holds each page's answer until the test gives it.
  bool holdPages = false;
  final pages = <Completer<RequestResult<VolunteerOrganizationDetail>>>[];
  RequestResult<NotificationSubscription>? createAnswer;

  @override
  // ignore: must_call_super
  void onInit() {}

  List<VolunteerProgram> programs = const [];

  RequestResult<VolunteerOrganizationDetail> _page() => RequestSuccess(
    VolunteerOrganizationDetail(
      organization: const VolunteerOrganization(
        id: 3,
        name: '서울 무료진료소',
        region: WorkRegion.seoul,
        sigungu: '종로구',
        openProgramCount: 2,
        programCount: 5,
      ),
      programs: programs,
      subscriptionId: alert,
    ),
  );

  @override
  Future<RequestResult<VolunteerOrganizationDetail>> getVolunteerOrganization(
    int organizationId,
  ) {
    operations.add('page');
    if (!holdPages) return Future.value(_page());
    final answer = Completer<RequestResult<VolunteerOrganizationDetail>>();
    pages.add(answer);
    return answer.future;
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess(saved);

  @override
  Future<RequestResult<NotificationSubscription>> createSubscription(
    NotificationSubscriptionDraft draft,
  ) async {
    operations.add('create');
    created.add(draft);
    return createAnswer ??
        RequestSuccess(
          NotificationSubscription(
            id: 9,
            type: draft.type,
            volunteerOrganization: draft.volunteerOrganization,
            eligibility: draft.eligibility,
          ),
        );
  }

  @override
  Future<RequestResult<bool>> deleteSubscription(int subscriptionId) async {
    operations.add('delete:$subscriptionId');
    alert = null;
    return RequestSuccess(true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late List<String> messages;
  late List<String> logs;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    api = _Api();
    Get.put<ApiClient>(api);
    messages = [];
    logs = [];
  });
  tearDown(Get.reset);

  var tags = 0;
  Future<VolunteerOrganizationController> open({
    bool pushTurnedOff = false,
  }) async {
    final page = Get.put(
      VolunteerOrganizationController(
        const VolunteerOrganizationRef(id: 3, name: '서울 무료진료소'),
        signedIn: () => true,
        showMessage: (message, {mainButton}) => messages.add(message),
        requestPermission: () async => PermissionStatus.granted,
        pushTurnedOff: () => pushTurnedOff,
        log: (name, _) => logs.add(name),
      ),
      tag: '${tags++}',
    );
    await pumpEventQueue();
    return page;
  }

  test('a page asked for before a bookmark was set still has it', () async {
    api
      ..programs = const [
        VolunteerProgram(
          id: 35,
          title: '무료 진료소 간호 봉사',
          organization: VolunteerOrganizationRef(id: 3, name: '서울 무료진료소'),
          category: VolunteerCategory.nursing,
          status: VolunteerStatus.open,
        ),
      ]
      ..holdPages = true;
    final page = await open();
    // On the program's own page, opened from elsewhere.
    VolunteerOrganizationController.applyBookmarkEverywhere(35, true);
    api.pages.single.complete(api._page());
    await pumpEventQueue();
    expect(page.programs.single.value.isBookmarked, isTrue);
  });

  group('the alert for new programs', () {
    test('is for whom the other volunteer alerts are for', () async {
      api.saved = const [
        NotificationSubscription(
          id: 1,
          type: NotificationSubscriptionType.volunteerKeyword,
          keyword: '의료봉사',
          eligibility: VolunteerEligibility.nurse,
        ),
      ];
      final page = await open();
      expect(page.hasAlert, isFalse);

      await page.toggleAlert();
      expect(page.hasAlert, isTrue);
      expect(api.created.single.toCreateJson(), {
        'type': 'VOLUNTEER_ORGANIZATION',
        'volunteerOrganizationId': 3,
        'eligibility': 'NURSE',
      });
      expect(messages, ['서울 무료진료소에 새 봉사가 올라오면 알려드릴게요.']);
      expect(logs, ['volunteer_organization_alert_on']);
    });

    test('before any, is for whom the feed is filtered for', () async {
      Get.put<VolunteerFilterService>(_Filter())
          .filterRx
          .value = const VolunteerFilter(
        eligibility: VolunteerEligibility.nursingStudent,
      );
      final page = await open(pushTurnedOff: true);

      await page.toggleAlert();
      expect(
        api.created.single.toCreateJson()['eligibility'],
        'NURSING_STUDENT',
      );
      // On, but it cannot reach the person until push is on.
      expect(messages, ['알림을 켰어요. 앱 설정에서 푸시 알림도 켜 주세요.']);
    });

    test('turns off', () async {
      api.alert = 5;
      final page = await open();
      expect(page.hasAlert, isTrue);

      await page.toggleAlert();
      expect(api.operations, ['page', 'delete:5']);
      expect(page.hasAlert, isFalse);
      expect(messages, ['서울 무료진료소 새 봉사 알림을 껐어요.']);
      expect(logs, ['volunteer_organization_alert_off']);
    });

    test('refused as already on, shows what the server has', () async {
      final page = await open();
      api
        ..createAnswer = RequestFail(null)
        ..alert = 6;

      await page.toggleAlert();
      expect(page.subscriptionId.value, 6);
      expect(messages, isEmpty);
    });

    test('is not undone by a page asked for before it changed', () async {
      final page = await open();
      api.holdPages = true;
      final refresh = page.load();
      await page.toggleAlert();
      expect(page.hasAlert, isTrue);

      // The server answers as it was before the alert was turned on.
      api.pages.single.complete(api._page());
      await refresh;
      expect(page.hasAlert, isTrue);
      expect(page.isLoading.value, isFalse);
    });

    test('changed in the alert settings reaches the open page', () async {
      final page = await open();
      api.alert = 7;
      VolunteerOrganizationController.alertsChanged();
      await pumpEventQueue();
      expect(page.subscriptionId.value, 7);
    });
  });

  testWidgets('its programs do not repeat whose they are', (tester) async {
    Get.put<AuthService>(_Auth(true));
    api.programs = [
      volunteerProgram(1, organization: '서울 무료진료소', title: '접수 안내'),
    ];
    await tester.pumpWidget(
      GetMaterialApp(
        home: TextButton(
          onPressed: () => Get.to(
            () => const VolunteerOrganizationView(),
            arguments: {
              'organization': const VolunteerOrganizationRef(
                id: 3,
                name: '서울 무료진료소',
              ),
            },
          ),
          child: const Text('기관 열기'),
        ),
      ),
    );
    await tester.tap(find.text('기관 열기'));
    await tester.pumpAndSettle();

    final line = find.byType(VolunteerProgramTile);
    Finder inLine(String text) =>
        find.descendant(of: line, matching: findText(text));
    expect(inLine('접수 안내'), findsOneWidget);
    expect(inLine('서울 무료진료소'), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('a guest is asked to sign in to get the alert (dark $dark)', (
      tester,
    ) async {
      Get.put<AuthService>(_Auth(false));
      await tester.pumpWidget(
        GetMaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          getPages: [
            GetPage(name: Routes.LOGIN, page: () => const Text('로그인 화면')),
          ],
          home: Builder(
            builder: (_) => TextButton(
              onPressed: () => Get.to(
                () => const VolunteerOrganizationView(),
                arguments: {
                  'organization': const VolunteerOrganizationRef(
                    id: 3,
                    name: '서울 무료진료소',
                  ),
                },
              ),
              child: const Text('기관 열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('기관 열기'));
      await tester.pumpAndSettle();

      expect(find.text('서울 종로구 · 모집 중 2개 · 전체 5개'), findsOneWidget);
      expect(find.text('새 봉사 알림'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('새 봉사 알림'));
      await tester.pumpAndSettle();
      expect(find.text('로그인 화면'), findsOneWidget);
      expect(api.operations, ['page']);
    });
  }
}
