import 'dart:async';
import 'dart:ui' as ui;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_filter_view.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:permission_handler/permission_handler.dart';

class _Api extends ApiClient {
  @override
  void onInit() {}

  final operations = <String>[];
  List<NotificationSubscription> existing = [];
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
    return await create?.call(draft) ??
        RequestSuccess(
          NotificationSubscription(
            id: operations.length,
            type: draft.type,
            keyword: draft.keyword,
            eventTypeCode: draft.eventTypeCode,
            eventTypeName: draft.eventTypeName,
            host: draft.host,
          ),
        );
  }

  @override
  Future<RequestResult<bool>> deleteSubscription(int id) async {
    operations.add('delete:$id');
    existing = [
      for (final subscription in existing)
        if (subscription.id != id) subscription,
    ];
    return RequestSuccess(true);
  }

  @override
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() async =>
      RequestSuccess(const []);
}

void main() {
  late _Api api;
  late String? uid;
  late NotificationFilterController controller;
  late Future<PermissionStatus> Function() permission;
  var permissions = 0;

  setUpAll(() => GetStorage.init(EventTypeCatalogService.storageBoxName));

  setUp(() async {
    await GetStorage(EventTypeCatalogService.storageBoxName).erase();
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

  testWidgets('empty conditions never subscribe or ask for permission', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('이 조건으로 알림 받기'));
    await tester.pumpAndSettle();
    expect(api.operations, isEmpty);
    expect(permissions, 0);
    expect(find.text('알림 받을 조건을 하나 이상 골라주세요.'), findsOneWidget);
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
        find.text('조건은 저장했어요. 푸시 알림을 받으려면 기기 알림 설정을 확인해 주세요.'),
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
