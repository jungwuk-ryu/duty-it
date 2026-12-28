import 'package:cached_network_image/cached_network_image.dart';
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/notifications/controllers/notifications_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/notifications/models/notification_summary.dart';
import 'package:duty_it/app/modules/notifications/views/notifications_view.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Api extends ApiClient {
  _Api(this.alarms, [this.older = const []]);

  final List<AppNotification> alarms;

  /// The pages after [alarms].
  final List<List<AppNotification>> older;
  final pages = <int>[];
  final deleted = <int>[];
  bool refusesDeletion = false;

  /// What the server answers for the alert conditions; none are saved.
  RequestResult<List<NotificationSubscription>> conditions = RequestSuccess([]);

  @override
  void onInit() {}

  @override
  Future<RequestResult<List<AppNotification>>> getNotificationList(
    int page, {
    int size = 10,
  }) async {
    pages.add(page);
    return RequestSuccess([alarms, ...older].elementAtOrNull(page) ?? const []);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => conditions;

  @override
  Future<RequestResult<bool>> readAllNotification() async =>
      RequestSuccess(true);

  @override
  Future<RequestResult<bool>> deleteNotification(int alarmId) async {
    deleted.add(alarmId);
    return refusesDeletion ? RequestFail(null) : RequestSuccess(true);
  }
}

AppNotification _alarm(int id, String sentAt, {bool isRead = true}) =>
    AppNotification.fromJson({
      'id': id,
      'type': 'EVENT_START',
      'isRead': isRead,
      'createdAt': sentAt,
      'target': {
        'targetType': 'EVENT',
        'event': {
          'id': id,
          'title': '행사 $id',
          'startAt': '2026-12-20T09:00:00',
        },
      },
    });

// Titles are drawn with their words kept whole.
Finder _title(String text) => find.text(AppUtils.keepWords(text));

void main() {
  setUp(() {
    // 21:00 on 5 December 2026, in Korea.
    NotificationSummary.clock = () => DateTime.utc(2026, 12, 5, 12);
  });
  tearDown(() {
    NotificationSummary.clock = DateTime.now;
    Get.reset();
  });

  Future<_Api> open(
    WidgetTester tester,
    List<AppNotification> alarms, [
    List<List<AppNotification>> older = const [],
  ]) async {
    final api = _Api(alarms, older);
    Get.put<ApiClient>(api);
    Get.put(NotificationsViewController());
    await tester.pumpWidget(
      GetMaterialApp(
        // Messages show above every page, as in the app.
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        home: const NotificationsView(),
      ),
    );
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('alarms are listed under the day they came', (tester) async {
    await open(tester, [
      _alarm(3, '2026-12-05T14:32:00', isRead: false),
      _alarm(2, '2026-12-04T20:00:00'),
      _alarm(1, '2026-12-01T09:00:00'),
    ]);

    final tops = [
      for (final row in [
        find.text('오늘'),
        _title('행사 3'),
        find.text('어제'),
        _title('행사 2'),
        find.text('최근 7일'),
        _title('행사 1'),
      ])
        tester.getTopLeft(row).dy,
    ];
    expect(tops, [...tops]..sort());
  });

  testWidgets('a tab goes on to older alarms until they fill the screen', (
    tester,
  ) async {
    AppNotification job(int id) => AppNotification.fromJson({
      'id': id,
      'type': 'JOB_SUBSCRIPTION_KEYWORD',
      'isRead': true,
      'createdAt': '2026-12-01T09:00:00',
      'target': {
        'targetType': 'JOB_POSTING',
        'jobPosting': {'id': id, 'title': '공고 $id'},
      },
    });
    final api = await open(
      tester,
      [
        job(100),
        for (var id = 99; id > 80; id--) _alarm(id, '2026-12-01T09:00:00'),
      ],
      [
        for (final last in [80, 60, 40, 20])
          [for (var id = last; id > last - 20; id--) job(id)],
      ],
    );
    // One screen of all the alarms is enough to begin with.
    expect(api.pages, [0]);

    await tester.tap(find.text('채용'));
    await tester.pumpAndSettle();

    expect(_title('공고 100'), findsOneWidget);
    expect(_title('공고 80'), findsOneWidget);
    // And no further than that.
    expect(api.pages, [0, 1]);
  });

  testWidgets('an event alarm leads with its poster, a posting with the jobs '
      'icon', (tester) async {
    const poster = 'https://example.invalid/poster.png';
    await tester.runAsync(() async {
      final image = await createTestImage();
      tester.binding.imageCache.putIfAbsent(
        const CachedNetworkImageProvider(poster),
        () =>
            OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image))),
      );
    });
    addTearDown(tester.binding.imageCache.clear);

    await open(tester, [
      AppNotification.fromJson({
        'id': 2,
        'type': 'EVENT_SUBSCRIPTION_KEYWORD',
        'isRead': true,
        'createdAt': '2026-12-05T14:32:00',
        'target': {
          'targetType': 'EVENT',
          'event': {'id': 2, 'title': '행사 2', 'thumbnail': poster},
        },
      }),
      AppNotification.fromJson({
        'id': 1,
        'type': 'JOB_SUBSCRIPTION_KEYWORD',
        'isRead': true,
        'createdAt': '2026-12-05T09:12:00',
        'target': {
          'targetType': 'JOB_POSTING',
          'jobPosting': {
            'id': 1,
            'wantedTitle': '병동 간호사 모집',
            'corpNm': '엔케이세종병원',
            'receiptCloseDt': '20261231',
          },
        },
      }),
    ]);

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const CachedNetworkImageProvider(poster),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppAssetIcon && widget.asset == Assets.icons.job.path,
      ),
      findsOneWidget,
    );
  });

  testWidgets('volunteer alarms show under their own tab with their icon', (
    tester,
  ) async {
    await open(tester, [
      AppNotification.fromJson({
        'id': 2,
        'type': 'VOLUNTEER_RECRUITMENT_END',
        'isRead': true,
        'createdAt': '2026-12-05T09:00:00',
        'target': {
          'targetType': 'VOLUNTEER_PROGRAM',
          'volunteerProgram': {
            'id': 35,
            'title': '무료 진료소 간호 봉사',
            'organization': {'id': 3, 'name': '서울 무료진료소'},
            'category': 'NURSING',
            'status': 'OPEN',
            'recruitEndDate': '2026-12-06',
          },
        },
      }),
      _alarm(1, '2026-12-05T08:00:00'),
    ]);
    expect(_title('무료 진료소 간호 봉사'), findsOneWidget);
    expect(find.byIcon(Icons.volunteer_activism_outlined), findsOneWidget);

    await tester.tap(find.text('봉사'));
    await tester.pumpAndSettle();
    expect(_title('무료 진료소 간호 봉사'), findsOneWidget);
    expect(_title('행사 1'), findsNothing);
    // Without a condition, the tab leads to choosing one.
    expect(_title('봉사 맞춤 알림 조건이 없어요'), findsOneWidget);
    expect(_title('조건을 정하면 새 봉사를 알려 드려요'), findsOneWidget);

    await tester.tap(find.text('행사'));
    await tester.pumpAndSettle();
    expect(_title('무료 진료소 간호 봉사'), findsNothing);
    expect(_title('행사 1'), findsOneWidget);
  });

  testWidgets('an alarm about friends opens their page', (tester) async {
    final opened = <AppLink>[];
    Get.put(
      AppLinkService(open: (link) async => opened.add(link)),
    ).markNavigationReady();
    await open(tester, [
      AppNotification.fromJson({
        'id': 1,
        'type': 'MEETUP_INVITED',
        'isRead': false,
        'createdAt': '2026-12-05T20:00:00',
        'title': '하은님이 물어봤어요',
        'body': '12월 30일(수)에 볼래? 나는 하루 종일 비어.',
        'link': '/meetups/2026-12-30',
        'target': null,
      }),
    ]);
    expect(find.byIcon(Icons.event_available_outlined), findsOneWidget);
    await tester.tap(_title('하은님이 물어봤어요'));
    expect(opened, [MeetupLink(DateTime.utc(2026, 12, 30))]);
  });

  testWidgets('the tabs wrap where larger text does not fit', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 780)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, []);

    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('채용')).right, lessThan(360));
  });

  testWidgets('conditions that did not load are not said to be missing', (
    tester,
  ) async {
    final api = await open(tester, [_alarm(1, '2026-12-05T08:00:00')]);
    final missing = _title('행사공고 맞춤 알림 조건이 없어요');
    await tester.tap(find.text('행사'));
    await tester.pumpAndSettle();
    expect(missing, findsOneWidget);

    Get.delete<NotificationsViewController>(force: true);
    api.conditions = RequestFail(null);
    final controller = Get.put(NotificationsViewController());
    await tester.pumpWidget(
      GetMaterialApp(key: UniqueKey(), home: const NotificationsView()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('행사'));
    await tester.pumpAndSettle();
    expect(missing, findsNothing);

    api.conditions = RequestSuccess([]);
    await controller.fetchSubscriptions();
    await tester.pumpAndSettle();
    expect(missing, findsOneWidget);
  });

  testWidgets('an alarm that could not be deleted stays, and it is said', (
    tester,
  ) async {
    final api = await open(tester, [
      _alarm(2, '2026-12-05T14:32:00'),
      _alarm(1, '2026-12-05T09:00:00'),
    ]);
    api.refusesDeletion = true;

    await tester.drag(_title('행사 2'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(api.deleted, [2]);
    expect(_title('행사 2'), findsOneWidget);
    expect(findText('알림을 삭제하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    api.refusesDeletion = false;
    await tester.drag(_title('행사 2'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(_title('행사 2'), findsNothing);
    expect(_title('행사 1'), findsOneWidget);
    expect(findTextContaining('삭제하지 못했어요'), findsNothing);
  });

  testWidgets('screen readers hear an unread alarm and can delete it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = await open(tester, [
      _alarm(3, '2026-12-05T14:32:00', isRead: false),
      _alarm(2, '2026-12-04T20:00:00'),
    ]);

    final unread = find.bySemanticsLabel(RegExp('^읽지 않음'));
    expect(
      tester.getSemantics(unread),
      isSemantics(
        label:
            '읽지 않음, 행사 시작 · 북마크한 행사, 행사 3, '
            '12월 20일 (일) 09:00 시작, 14:32',
        isButton: true,
        hasTapAction: true,
        customActions: [const CustomSemanticsAction(label: '삭제')],
      ),
    );
    expect(find.bySemanticsLabel(RegExp('^행사 시작.*행사 2')), findsOneWidget);

    final node = tester.getSemantics(unread);
    node.owner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: '삭제'),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.deleted, [3]);
    expect(_title('행사 3'), findsNothing);
    expect(_title('행사 2'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('an empty list says what will arrive and leads to settings', (
    tester,
  ) async {
    await open(tester, []);

    expect(find.text('아직 받은 알림이 없어요'), findsOneWidget);
    expect(find.text('알림 설정'), findsOneWidget);
  });
}
