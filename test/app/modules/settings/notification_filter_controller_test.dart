import 'dart:async';
import 'dart:ui' as ui;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_filter_view.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../helpers/shown_text.dart';

class _Api extends ApiClient {
  @override
  void onInit() {}

  final operations = <String>[];
  final created = <NotificationSubscriptionDraft>[];
  List<NotificationSubscription> existing = [];
  RequestResult<bool>? deletionFailure;

  /// Organizations found for a keyword, and for none.
  Map<String?, List<VolunteerOrganization>> organizations = {};
  bool organizationsFail = false;

  @override
  Future<EventTypeListAnswer> getEventTypes({String? etag}) async =>
      const EventTypesUnavailable();
  Future<RequestResult<List<NotificationSubscription>>> Function()? fetch;
  Future<RequestResult<NotificationSubscription>> Function(
    NotificationSubscriptionDraft draft,
  )?
  create;

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => await fetch?.call() ?? RequestSuccess(existing);

  @override
  Future<RequestResult<NotificationSubscription>> createSubscription(
    NotificationSubscriptionDraft draft,
  ) async {
    operations.add('create:${draft.key}');
    created.add(draft);
    return await create?.call(draft) ??
        RequestSuccess(
          NotificationSubscription(
            id: operations.length,
            type: draft.type,
            keyword: draft.keyword,
            eventTypeCode: draft.eventTypeCode,
            eventTypeName: draft.eventTypeName,
            host: draft.host,
            volunteerOrganization: draft.volunteerOrganization,
            region: draft.region,
            sigungu: draft.sigungu,
            eligibility: draft.eligibility,
          ),
        );
  }

  @override
  Future<RequestResult<List<VolunteerOrganization>>>
  searchVolunteerOrganizations({String? keyword, int size = 20}) async =>
      organizationsFail
      ? RequestFail(null)
      : RequestSuccess(organizations[keyword] ?? const []);

  @override
  Future<RequestResult<bool>> deleteSubscription(int id) async {
    operations.add('delete:$id');
    if (deletionFailure case final failure?) return failure;
    existing = [
      for (final subscription in existing)
        if (subscription.id != id) subscription,
    ];
    return RequestSuccess(true);
  }

  @override
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() async =>
      RequestSuccess(const []);

  @override
  Future<RequestResult<List<Host>>> getHosts({
    int page = 0,
    int size = 10,
    SortDirection? sortDirection,
    String? field,
  }) async => RequestSuccess(const [
    Host(id: 1, name: '대한간호협회'),
    Host(id: 2, name: '달빛병원'),
  ]);
}

/// The feed's filter, without the storage it keeps it in.
class _Filter extends VolunteerFilterService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  late _Api api;
  late String? uid;
  late NotificationFilterController controller;
  late Future<PermissionStatus> Function() permission;
  var permissions = 0;

  setUpAll(() => LocalBox.init(EventTypeCatalogService.storageBoxName));

  setUp(() async {
    await LocalBox(EventTypeCatalogService.storageBoxName).erase();
    Get.reset();
    Get.testMode = true;
    uid = 'A';
    permissions = 0;
    api = Get.put<ApiClient>(_Api()) as _Api;
    permission = () async => PermissionStatus.granted;
    controller = NotificationFilterController(
      currentUid: () => uid,
      requestPermission: () async {
        permissions++;
        api.operations.add('permission');
        return permission();
      },
    );
  });
  tearDown(Get.reset);

  Future<void> mount(
    WidgetTester tester, {
    NotificationFilterMode mode = NotificationFilterMode.event,
    double scale = 1,
    double keyboard = 0,
    bool hinge = false,
    String? edge,
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: EdgeInsets.only(bottom: keyboard),
            displayFeatures: hinge
                ? const [
                    ui.DisplayFeature(
                      bounds: Rect.fromLTWH(480, 0, 24, 700),
                      type: ui.DisplayFeatureType.hinge,
                      state: ui.DisplayFeatureState.postureHalfOpened,
                    ),
                  ]
                : [],
          ),
          child: DuoLayoutScope(
            data: DuoLayoutData(isDuo: edge != null, verticalBarEdge: edge),
            child: Overlay(
              initialEntries: [OverlayEntry(builder: (_) => child!)],
            ),
          ),
        ),
        home: Scaffold(
          body: Builder(
            builder: (_) => TextButton(
              onPressed: () => Get.to(
                () => const NotificationFilterView(),
                arguments: mode,
                binding: BindingsBuilder(
                  () => Get.put<NotificationFilterController>(controller),
                ),
              ),
              child: const Text('알림 설정 열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('알림 설정 열기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  for (final (size, scale, keyboard, hinge) in [
    (const Size(320, 568), 2.0, 0.0, false),
    (const Size(390, 844), 1.0, 300.0, false),
    (const Size(1280, 800), 1.0, 0.0, false),
    (const Size(1000, 700), 1.0, 0.0, true),
  ]) {
    testWidgets(
      'settings remain usable in $size / $scale / keyboard $keyboard / hinge $hinge',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await mount(tester, scale: scale, keyboard: keyboard, hinge: hinge);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final save = find.widgetWithText(AppNormalButton, '이 조건으로 알림 받기');
        expect(save.hitTestable(), findsOneWidget);
        final bounds = tester.getRect(save);
        expect(bounds.bottom, lessThanOrEqualTo(size.height - keyboard));
        expect(bounds.right, lessThanOrEqualTo(hinge ? 480 : size.width));
        await tester.scrollUntilVisible(
          find.text('찾으시는 주최기관을 검색해 보세요.'),
          120,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text('찾으시는 주최기관을 검색해 보세요.').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await finish(tester);
      },
    );
  }

  for (final edge in ['left', 'right']) {
    for (final dark in [false, true]) {
      testWidgets(
        'subscription form reuses detail chrome and avoids the Duo $edge rail (dark $dark)',
        (tester) async {
          tester.view.physicalSize = const Size(466, 678);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await mount(tester, edge: edge, dark: dark);
          await tester.pumpAndSettle();
          expect(find.byType(DuitDetailScaffold), findsOneWidget);
          expect(find.byType(DuitAppBarActions), findsNWidgets(2));
          final save = tester.getRect(find.byType(AppNormalButton));
          final action = tester.getRect(find.byTooltip('알림 조건 초기화'));
          if (edge == 'right') {
            expect(save.right, lessThanOrEqualTo(action.left));
          } else {
            expect(save.left, greaterThanOrEqualTo(action.right));
          }
          expect(tester.takeException(), isNull);
          await finish(tester);
        },
      );
    }
  }

  testWidgets(
    'loading and failed reads disable saving, and retry restores the form',
    (tester) async {
      final response =
          Completer<RequestResult<List<NotificationSubscription>>>();
      api.fetch = () => response.future;
      await mount(tester);
      expect(
        tester.widget<AppNormalButton>(find.byType(AppNormalButton)).enabled,
        isFalse,
      );
      response.complete(RequestFail(null));
      await tester.pumpAndSettle();
      expect(find.text('알림 조건을 불러오지 못했어요.'), findsOneWidget);
      expect(permissions, 0);
      api.fetch = null;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppNormalButton>(find.byType(AppNormalButton)).enabled,
        isTrue,
      );
      expect(find.text('선택한 조건 중 하나라도 맞는 새 행사를 알려드려요.'), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets('leaving while it saves keeps the page below', (tester) async {
    final saved = Completer<RequestResult<NotificationSubscription>>();
    api.create = (_) => saved.future;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Text('홈')),
      ),
    );
    Get.to(() => const Scaffold(body: Text('알림 설정')));
    await tester.pumpAndSettle();
    Get.to(
      () => const NotificationFilterView(),
      arguments: NotificationFilterMode.event,
      binding: BindingsBuilder(
        () => Get.put<NotificationFilterController>(controller),
      ),
    );
    await tester.pumpAndSettle();
    controller.keywordController.text = '간호';
    controller.addKeyword();
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 조건으로 알림 받기'));
    await tester.pump();
    expect(find.text('저장 중'), findsOneWidget);

    Get.key.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    saved.complete(
      RequestSuccess(
        const NotificationSubscription(
          id: 1,
          type: NotificationSubscriptionType.eventKeyword,
          keyword: '간호',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('알림 설정'), findsOneWidget);
    expect(find.text('홈'), findsNothing);
    await finish(tester);
  });

  testWidgets('a keyword typed but not added is saved too', (tester) async {
    await mount(tester);
    final keyword = find.byType(TextField).first;
    await tester.enterText(keyword, '!!');
    await tester.tap(find.text('이 조건으로 알림 받기'));
    await tester.pumpAndSettle();
    expect(api.operations, isEmpty);
    expect(findText('키워드에 글자나 숫자를 넣어 주세요.'), findsOneWidget);
    expect(find.byType(NotificationFilterView), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.enterText(keyword, '보수교육');
    await tester.tap(find.text('이 조건으로 알림 받기'));
    await tester.pumpAndSettle();
    expect([for (final draft in api.created) draft.keyword], ['보수교육']);
    expect(find.byType(NotificationFilterView), findsNothing);
    await finish(tester);
  });

  testWidgets('turning the alerts off saves no keyword left in the field', (
    tester,
  ) async {
    api.existing = const [
      NotificationSubscription(
        id: 3,
        type: NotificationSubscriptionType.eventKeyword,
        keyword: '간호',
      ),
    ];
    await mount(tester);
    await tester.tap(find.widgetWithText(FilterChip, '간호'));
    await tester.enterText(find.byType(TextField).first, '보수교육');
    await tester.pumpAndSettle();
    await tester.tap(find.text('맞춤 알림 해제'));
    await tester.pumpAndSettle();
    expect(api.operations, ['delete:3']);
    await finish(tester);
  });

  testWidgets('empty conditions never subscribe or ask for permission', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('이 조건으로 알림 받기'));
    await tester.pumpAndSettle();
    expect(api.operations, isEmpty);
    expect(permissions, 0);
    expect(findText('알림 받을 조건을 하나 이상 골라주세요.'), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
    'permission is requested after successful explicit selection and save',
    (tester) async {
      final response = Completer<RequestResult<NotificationSubscription>>();
      api.create = (_) => response.future;
      await mount(tester);
      controller.toggleEventType(EventType.CONTINUING_EDUCATION.info);
      await tester.pump();
      await tester.tap(find.text('이 조건으로 알림 받기'));
      await tester.pump();
      expect(api.operations, ['create:EVENT_TYPE:CONTINUING_EDUCATION']);
      expect(permissions, 0);
      controller.resetDrafts();
      expect(controller.drafts.length, 1);
      response.complete(
        RequestSuccess(
          const NotificationSubscription(
            id: 1,
            type: NotificationSubscriptionType.eventType,
            eventTypeCode: 'CONTINUING_EDUCATION',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.operations.last, 'permission');
      expect(find.byType(NotificationFilterView), findsNothing);
      expect(permissions, 1);
      await finish(tester);
    },
  );

  testWidgets(
    'a partial save retries only the remaining condition and keeps the draft',
    (tester) async {
      var failing = true;
      api.create = (draft) async {
        if (draft.eventTypeCode == 'VOLUNTEER' && failing) {
          return RequestFail(null);
        }
        return RequestSuccess(
          NotificationSubscription(
            id: 1,
            type: draft.type,
            eventTypeCode: draft.eventTypeCode,
          ),
        );
      };
      await mount(tester);
      controller.toggleEventType(EventType.CONTINUING_EDUCATION.info);
      controller.toggleEventType(EventType.VOLUNTEER.info);
      await controller.apply();
      await tester.pumpAndSettle();
      expect(permissions, 0);
      expect(controller.drafts.length, 2);
      failing = false;
      await controller.apply();
      await tester.pumpAndSettle();
      expect(api.operations, [
        'create:EVENT_TYPE:CONTINUING_EDUCATION',
        'create:EVENT_TYPE:VOLUNTEER',
        'create:EVENT_TYPE:VOLUNTEER',
        'permission',
      ]);
      await finish(tester);
    },
  );

  testWidgets('removing subscriptions asks for no permission', (tester) async {
    api.existing = const [
      NotificationSubscription(
        id: 4,
        type: NotificationSubscriptionType.eventType,
        eventTypeCode: 'VOLUNTEER',
      ),
    ];
    await mount(tester);
    controller.resetDrafts();
    await tester.pump();
    await tester.tap(find.text('맞춤 알림 해제'));
    await tester.pumpAndSettle();
    expect(api.operations, ['delete:4']);
    expect(permissions, 0);
    await finish(tester);
  });

  testWidgets('removing a keyword removes every copy the server kept', (
    tester,
  ) async {
    // Saved before the server counted these as one keyword.
    api.existing = const [
      NotificationSubscription(
        id: 4,
        type: NotificationSubscriptionType.eventKeyword,
        keyword: '보수교육 서울',
      ),
      NotificationSubscription(
        id: 5,
        type: NotificationSubscriptionType.eventKeyword,
        keyword: '서울 보수교육',
      ),
    ];
    await mount(tester);
    expect(controller.drafts.length, 1);

    controller.resetDrafts();
    await tester.pump();
    await tester.tap(find.text('맞춤 알림 해제'));
    await tester.pumpAndSettle();

    expect(api.operations, ['delete:4', 'delete:5']);
    expect(api.existing, isEmpty);
    await finish(tester);
  });

  testWidgets('a company alert turned off here is off on the company’s page', (
    tester,
  ) async {
    api.existing = const [
      NotificationSubscription(
        id: 4,
        type: NotificationSubscriptionType.jobCompany,
        company: NotificationCompany(id: 7, name: '한빛병원'),
      ),
    ];
    final companies = Get.put(
      CompanyService(
        api: () => api,
        currentUid: () => uid,
        log: (_, _) {},
        showMessage: (_, {mainButton}) {},
      ),
    );
    await companies.loadAlerts();
    expect(companies.hasAlert(7), isTrue);

    await mount(tester, mode: NotificationFilterMode.job);
    controller.resetDrafts();
    await tester.pump();
    await tester.tap(find.text('맞춤 알림 해제'));
    await tester.pumpAndSettle();

    expect(api.operations, ['delete:4']);
    expect(companies.hasAlert(7), isFalse);
    await finish(tester);
  });

  testWidgets(
    'denied permission preserves the saved condition and gives accurate feedback',
    (tester) async {
      permission = () async => PermissionStatus.permanentlyDenied;
      await mount(tester);
      controller.toggleEventType(EventType.VOLUNTEER.info);
      await controller.apply();
      await tester.pumpAndSettle();
      expect(api.operations, ['create:EVENT_TYPE:VOLUNTEER', 'permission']);
      expect(
        findText('조건은 저장했어요. 푸시 알림을 받으려면 기기 알림 설정을 확인해 주세요.'),
        findsOneWidget,
      );
      expect(find.byType(NotificationFilterView), findsNothing);
      await finish(tester);
    },
  );

  testWidgets(
    'switching account during a write prevents remaining writes and permission prompts',
    (tester) async {
      final response = Completer<RequestResult<NotificationSubscription>>();
      api.create = (_) => response.future;
      await mount(tester);
      controller.toggleEventType(EventType.VOLUNTEER.info);
      controller.toggleEventType(EventType.CONFERENCE.info);
      final saving = controller.apply();
      await tester.pump();
      uid = 'B';
      response.complete(
        RequestSuccess(
          const NotificationSubscription(
            id: 1,
            type: NotificationSubscriptionType.eventType,
          ),
        ),
      );
      await saving;
      expect(api.operations.length, 1);
      expect(permissions, 0);
      await finish(tester);
    },
  );

  group('volunteer alerts', () {
    const seoul = NotificationSubscription(
      id: 41,
      type: NotificationSubscriptionType.volunteerRegion,
      region: WorkRegion.seoul,
      eligibility: VolunteerEligibility.nursingStudent,
    );
    const busan = NotificationSubscription(
      id: 42,
      type: NotificationSubscriptionType.volunteerRegion,
      region: WorkRegion.busan,
      eligibility: VolunteerEligibility.all,
    );

    testWidgets('an unrelated edit leaves mixed eligibilities intact', (
      tester,
    ) async {
      api.existing = const [seoul, busan];
      await mount(tester, mode: NotificationFilterMode.volunteer);
      controller.keywordController.text = '보건';
      await controller.apply();
      expect(api.operations, ['create:VOLUNTEER_KEYWORD:보건', 'permission']);
      expect(api.existing, [seoul, busan]);
      await finish(tester);
    });

    testWidgets('a failed addition leaves every previous condition in place', (
      tester,
    ) async {
      api.existing = const [seoul, busan];
      api.create = (_) async => RequestFail(null);
      await mount(tester, mode: NotificationFilterMode.volunteer);
      controller.selectEligibility(VolunteerEligibility.nurse);
      controller.keywordController.text = '보건';
      await controller.apply();
      expect(api.operations, ['create:VOLUNTEER_KEYWORD:보건']);
      expect(api.existing, [seoul, busan]);
      await finish(tester);
    });

    testWidgets('a rejected delete cannot revive an externally removed alert', (
      tester,
    ) async {
      api.existing = const [seoul, busan];
      await mount(tester, mode: NotificationFilterMode.volunteer);
      api.existing = const [busan];
      api.deletionFailure = RequestFail(const Response(statusCode: 400));
      controller.selectEligibility(VolunteerEligibility.nurse);
      await controller.apply();
      expect(api.operations, ['delete:41']);
      await finish(tester);
    });

    testWidgets('a failed replacement restores its original and stops', (
      tester,
    ) async {
      api.existing = const [seoul, busan];
      var fail = true;
      api.create = (draft) async {
        if (fail) {
          fail = false;
          throw TimeoutException('replacement');
        }
        final saved = NotificationSubscription(
          id: 100 + api.created.length,
          type: draft.type,
          region: draft.region,
          eligibility: draft.eligibility,
        );
        api.existing.add(saved);
        return RequestSuccess(saved);
      };
      await mount(tester, mode: NotificationFilterMode.volunteer);
      controller.selectEligibility(VolunteerEligibility.nurse);
      await controller.apply();
      expect(api.operations, [
        'delete:41',
        'create:VOLUNTEER_REGION:seoul:',
        'create:VOLUNTEER_REGION:seoul:',
      ]);
      expect(api.existing.first, busan);
      expect(api.existing.last.eligibility, seoul.eligibility);
      expect(controller.drafts, hasLength(2));
      expect(controller.eligibility.value, VolunteerEligibility.nurse);

      await controller.apply();
      expect(api.operations.skip(3), [
        'delete:102',
        'create:VOLUNTEER_REGION:seoul:',
        'delete:42',
        'create:VOLUNTEER_REGION:busan:',
        'permission',
      ]);
      expect(
        api.existing.map((item) => item.eligibility),
        everyElement(VolunteerEligibility.nurse),
      );
      await finish(tester);
    });

    testWidgets('an applied change with a lost reply is not rolled back', (
      tester,
    ) async {
      api.existing = const [seoul];
      api.create = (draft) async {
        api.existing.add(
          NotificationSubscription(
            id: 101,
            type: draft.type,
            region: draft.region,
            eligibility: draft.eligibility,
          ),
        );
        return RequestFail(null);
      };
      await mount(tester, mode: NotificationFilterMode.volunteer);
      controller.selectEligibility(VolunteerEligibility.nurse);
      await controller.apply();
      expect(api.operations, [
        'delete:41',
        'create:VOLUNTEER_REGION:seoul:',
        'permission',
      ]);
      expect(api.existing.single.eligibility, VolunteerEligibility.nurse);
      await finish(tester);
    });

    testWidgets('a replacement never restores a condition to a new account', (
      tester,
    ) async {
      api.existing = const [seoul, busan];
      api.create = (_) async {
        uid = 'B';
        return RequestFail(null);
      };
      await mount(tester, mode: NotificationFilterMode.volunteer);
      controller.selectEligibility(VolunteerEligibility.nurse);
      await controller.apply();
      expect(api.operations, ['delete:41', 'create:VOLUNTEER_REGION:seoul:']);
      expect(api.existing, [busan]);
      await finish(tester);
    });

    testWidgets('a failed recovery keeps the draft for another save', (
      tester,
    ) async {
      api.existing = const [seoul, busan];
      api.create = (_) async => RequestFail(null);
      await mount(tester, mode: NotificationFilterMode.volunteer);
      controller.selectEligibility(VolunteerEligibility.nurse);
      await controller.apply();
      expect(api.existing, [busan]);
      expect(permissions, 0);
      expect(controller.drafts, hasLength(2));
      api.create = null;
      await controller.apply();
      expect(api.operations.skip(3), [
        'create:VOLUNTEER_REGION:seoul:',
        'delete:42',
        'create:VOLUNTEER_REGION:busan:',
        'permission',
      ]);
      await finish(tester);
    });

    testWidgets('start out for those the feed is filtered for', (tester) async {
      Get.put<VolunteerFilterService>(_Filter())
          .filterRx
          .value = const VolunteerFilter(
        eligibility: VolunteerEligibility.nurse,
      );
      await mount(tester, mode: NotificationFilterMode.volunteer);
      await tester.pumpAndSettle();
      expect(controller.eligibility.value, VolunteerEligibility.nurse);

      controller.toggleRegion(WorkRegion.busan);
      await tester.pump();
      await tester.tap(find.text('이 조건으로 알림 받기'));
      await tester.pumpAndSettle();

      expect(api.operations, ['create:VOLUNTEER_REGION:busan:', 'permission']);
      expect(api.created.single.toCreateJson(), {
        'type': 'VOLUNTEER_REGION',
        'region': 'BUSAN',
        'eligibility': 'NURSE',
      });
      await finish(tester);
    });

    testWidgets('saved for others are saved again for whom is chosen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api.existing = const [
        NotificationSubscription(
          id: 4,
          type: NotificationSubscriptionType.volunteerKeyword,
          keyword: '의료봉사',
          eligibility: VolunteerEligibility.nursingStudent,
        ),
        NotificationSubscription(
          id: 5,
          type: NotificationSubscriptionType.volunteerRegion,
          region: WorkRegion.seoul,
          eligibility: VolunteerEligibility.nursingStudent,
        ),
        NotificationSubscription(
          id: 6,
          type: NotificationSubscriptionType.volunteerRegion,
          region: WorkRegion.seoul,
          sigungu: '종로구',
          eligibility: VolunteerEligibility.all,
        ),
      ];
      await mount(tester, mode: NotificationFilterMode.volunteer);
      await tester.pumpAndSettle();
      // Most of them were for nursing students.
      expect(controller.eligibility.value, VolunteerEligibility.nursingStudent);
      // The district shows apart from the region chips.
      expect(find.text('서울 종로구'), findsOneWidget);

      await tester.tap(find.text('간호사'));
      controller.toggleRegion(WorkRegion.seoul);
      await tester.pump();
      await tester.tap(find.text('이 조건으로 알림 받기'));
      await tester.pumpAndSettle();

      // Each goes before it comes back: the server keeps one per keyword
      // or region.
      expect(api.operations, [
        'delete:4',
        'create:VOLUNTEER_KEYWORD:의료봉사',
        'delete:6',
        'create:VOLUNTEER_REGION:seoul:종로구',
        'delete:5',
        'permission',
      ]);
      expect(api.created.map((draft) => draft.toCreateJson()['eligibility']), [
        'NURSE',
        'NURSE',
      ]);
      await finish(tester);
    });

    testWidgets('an organization picked from a search stays listed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api.organizations = {
        null: const [
          VolunteerOrganization(
            id: 1,
            name: '대한적십자사 서울지사',
            region: WorkRegion.seoul,
            sigungu: '중구',
            openProgramCount: 12,
          ),
        ],
        '호스피스': const [
          VolunteerOrganization(
            id: 2,
            name: '샘물호스피스',
            region: WorkRegion.gyeonggi,
            sigungu: '용인시',
            openProgramCount: 3,
          ),
        ],
      };
      await mount(tester, mode: NotificationFilterMode.volunteer);
      await tester.pumpAndSettle();
      expect(find.text('모집 중인 봉사가 많은 기관'), findsOneWidget);
      expect(find.text('서울 중구 · 모집 중 12개'), findsOneWidget);

      final search = find.widgetWithText(TextField, '기관 이름으로 찾아 보세요.');
      await tester.enterText(search, '호스피스');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('모집 중인 봉사가 많은 기관'), findsNothing);
      expect(find.text('대한적십자사 서울지사'), findsNothing);
      await tester.tap(find.text('샘물호스피스'));
      await tester.pump();
      expect(
        controller.isOrganizationSelected(api.organizations['호스피스']!.single),
        isTrue,
      );

      await tester.enterText(search, '');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      // Unchecked, it stays where it was to be checked again.
      await tester.tap(find.text('샘물호스피스'));
      await tester.pump();
      expect(find.text('샘물호스피스'), findsOneWidget);
      expect(find.text('대한적십자사 서울지사'), findsOneWidget);
      await tester.tap(find.text('샘물호스피스'));
      await tester.pump();

      await tester.tap(find.text('이 조건으로 알림 받기'));
      await tester.pumpAndSettle();
      expect(api.created.single.toCreateJson(), {
        'type': 'VOLUNTEER_ORGANIZATION',
        'volunteerOrganizationId': 2,
        'eligibility': 'ALL',
      });
      await finish(tester);
    });

    testWidgets('a failed organization search can be tried again', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await mount(tester, mode: NotificationFilterMode.volunteer);
      await tester.pumpAndSettle();
      expect(find.text('기관 이름을 입력하면 바로 찾아 고를 수 있어요.'), findsOneWidget);

      api.organizationsFail = true;
      final search = find.widgetWithText(TextField, '기관 이름으로 찾아 보세요.');
      await tester.enterText(search, '없는기관');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(
        find.text('기관을 찾지 못했어요.\n연결 상태를 확인하고 다시 시도해 주세요.'),
        findsOneWidget,
      );

      api.organizationsFail = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text('찾는 기관이 없어요. 기관 이름의 일부만 입력해 보세요.'), findsOneWidget);
      await finish(tester);
    });

    for (final dark in [false, true]) {
      testWidgets('fit a small phone with large text (dark $dark)', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        api.organizations = {
          null: const [
            VolunteerOrganization(
              id: 1,
              name: '국립중앙의료원 호스피스완화의료센터 자원봉사단',
              region: WorkRegion.seoul,
              sigungu: '중구',
              openProgramCount: 4,
            ),
          ],
        };
        await mount(
          tester,
          mode: NotificationFilterMode.volunteer,
          scale: 2,
          dark: dark,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('국립중앙의료원 호스피스완화의료센터 자원봉사단'),
          120,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await finish(tester);
      });
    }
  });

  testWidgets('hosts to hear of are picked from the list of them', (
    tester,
  ) async {
    await mount(tester);
    await tester.pumpAndSettle();
    final field = find.text('찾으시는 주최기관을 검색해 보세요.');
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.text('주최 선택'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);

    await tester.tap(find.text('달빛병원'));
    await tester.pumpAndSettle();
    expect(find.text('주최 선택'), findsNothing);
    expect(controller.isHostSelected(const Host(id: 2, name: '달빛병원')), isTrue);

    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);
    Navigator.of(tester.element(find.text('주최 선택'))).pop();
    await finish(tester);
  });

  testWidgets('volunteering is an event alert type only to one who chose it', (
    tester,
  ) async {
    api.existing = const [
      NotificationSubscription(
        id: 4,
        type: NotificationSubscriptionType.eventType,
        eventTypeCode: 'VOLUNTEER',
      ),
    ];
    await mount(tester);
    await tester.pumpAndSettle();
    expect(controller.eventTypes.where((type) => type.code == 'VOLUNTEER'), [
      const EventTypeInfo(code: 'VOLUNTEER', name: '봉사'),
    ]);
    await finish(tester);
  });

  testWidgets('new event alerts leave volunteering to its own', (tester) async {
    await mount(tester);
    await tester.pumpAndSettle();
    final codes = [for (final type in controller.eventTypes) type.code];
    expect(codes, isNot(contains('VOLUNTEER')));
    expect(codes, hasLength(EventType.values.length - 1));
    await finish(tester);
  });

  testWidgets(
    'type chips follow the server list and keep a saved type it lacks',
    (tester) async {
      // The service's own reading is tested on its own; here the list is
      // the one it last read.
      EventTypeCatalogService.ensureRegistered()
          .catalogRx
          .value = EventTypeCatalog.listed(const [
        EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
        EventTypeInfo(code: 'INTERNSHIP', name: '인턴십·수련', displayOrder: 95),
      ]);
      api.existing = const [
        NotificationSubscription(
          id: 9,
          type: NotificationSubscriptionType.eventType,
          eventTypeCode: 'OLD_KIND',
          eventTypeName: '옛 유형',
        ),
      ];
      await mount(tester);
      await tester.pumpAndSettle();
      expect(find.text('인턴십·수련'), findsOneWidget);
      expect(find.text('옛 유형'), findsOneWidget);
      expect(find.text('세미나'), findsNothing);

      await tester.ensureVisible(find.text('인턴십·수련'));
      await tester.tap(find.text('인턴십·수련'));
      await tester.ensureVisible(find.text('옛 유형'));
      await tester.tap(find.text('옛 유형'));
      await tester.pump();
      await controller.apply();
      await tester.pumpAndSettle();
      expect(api.operations, [
        'create:EVENT_TYPE:INTERNSHIP',
        'delete:9',
        'permission',
      ]);
      await finish(tester);
    },
  );
}
