import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/notifications/controllers/notifications_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/notifications/views/notifications_view.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

const _event = AppNotification(id: 1, type: 'EVENT_START', isRead: true);
const _job = AppNotification(
  id: 2,
  type: 'JOB_SUBSCRIPTION_KEYWORD',
  isRead: true,
);

class _Api extends ApiClient {
  final keys = <int>[];
  final requests = <Completer<RequestResult<List<AppNotification>>>>[];
  int markAsReadCount = 0;

  @override
  void onInit() {}

  @override
  Future<RequestResult<List<AppNotification>>> getNotificationList(
    int page, {
    int size = 10,
  }) {
    keys.add(page);
    final request = Completer<RequestResult<List<AppNotification>>>();
    requests.add(request);
    return request.future;
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess([]);

  @override
  Future<RequestResult<bool>> readAllNotification() async {
    markAsReadCount++;
    return RequestSuccess(true);
  }
}

/// Pages alarms by offset like the server, newest first.
class _OffsetApi extends ApiClient {
  _OffsetApi(int count)
    : alarms = [
        for (var i = 0; i < count; i++)
          AppNotification(id: 1000 - i, type: 'EVENT_START', isRead: true),
      ];

  final List<AppNotification> alarms;

  @override
  void onInit() {}

  @override
  Future<RequestResult<List<AppNotification>>> getNotificationList(
    int page, {
    int size = 10,
  }) async => RequestSuccess(alarms.skip(page * size).take(size).toList());

  @override
  Future<RequestResult<bool>> deleteNotification(int alarmId) async {
    alarms.removeWhere((alarm) => alarm.id == alarmId);
    return RequestSuccess(true);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess([]);

  @override
  Future<RequestResult<bool>> readAllNotification() async =>
      RequestSuccess(true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;

  setUp(() {
    api = _Api();
    Get.put<ApiClient>(api);
  });
  tearDown(Get.reset);

  testWidgets(
    'a bodyless error on an empty filter waits for the retry button',
    (tester) async {
      final controller = Get.put(NotificationsViewController());
      api.requests.single.complete(RequestSuccess([_event]));
      await tester.pumpWidget(const GetMaterialApp(home: NotificationsView()));
      await tester.tap(find.text('채용'));
      await tester.pump();
      expect(api.keys, [0, 1]);

      api.requests.last.complete(RequestFail(null));
      await tester.pumpAndSettle();
      expect(find.text('알림을 불러오지 못했어요'), findsOneWidget);
      expect(find.text('받은 채용 알림이 없어요'), findsNothing);

      await tester.tap(find.text('채용'));
      await controller
          .fetchNotificationList(); // The near-bottom scroll callback.
      await tester.pump();
      expect(api.keys, [0, 1]);

      await tester.tap(find.text('다시 시도'));
      expect(api.keys, [0, 1, 1]);
      api.requests.last.complete(RequestSuccess([_job]));
      await tester.pump();
      await tester.pump();
      // One alarm does not fill the screen, so it goes on.
      expect(api.keys, [0, 1, 1, 2]);
      api.requests.last.complete(RequestSuccess([]));
      await tester.pumpAndSettle();
      expect(controller.filteredNotifications, [_job]);
      expect(find.text('다시 시도'), findsNothing);
    },
  );

  test(
    'switching tabs while searching stops the scan at the current page',
    () async {
      final controller = Get.put(NotificationsViewController());
      controller.selectTab(NotificationTab.job);
      api.requests.single.complete(RequestSuccess([_event]));
      await Future<void>.delayed(Duration.zero);
      expect(api.keys, [0, 1]);

      controller.selectTab(NotificationTab.event);
      api.requests.last.complete(RequestSuccess([_job]));
      await Future<void>.delayed(Duration.zero);
      expect(api.keys, [0, 1]);
      expect(controller.filteredNotifications, [_event]);
      expect(controller.pagingState.isLoading, isFalse);
    },
  );

  test(
    'a late response cannot overwrite a refreshed page or restart its scan',
    () async {
      final controller = Get.put(NotificationsViewController());
      controller.selectTab(NotificationTab.job);
      final refresh = controller.refreshNotificationList();
      expect(api.keys, [0, 0]);
      api.requests.last.complete(RequestSuccess([_job]));
      await refresh;

      api.requests.first.complete(RequestSuccess([_event]));
      await Future<void>.delayed(Duration.zero);
      expect(controller.filteredNotifications, [_job]);
      expect(controller.pageError, isNull);
      expect(api.keys, [0, 0]);
    },
  );

  test(
    'closing the route drops its in-flight result and further requests',
    () async {
      final controller = Get.put(NotificationsViewController());
      controller.selectTab(NotificationTab.job);
      await Get.delete<NotificationsViewController>();
      api.requests.single.complete(RequestSuccess([_event]));
      await Future<void>.delayed(Duration.zero);
      expect(controller.pagingState.pages, isNull);
      expect(api.keys, [0]);
      expect(api.markAsReadCount, 0);
    },
  );

  test('alarms a refresh brings are marked read too', () async {
    final controller = Get.put(NotificationsViewController());
    api.requests.single.complete(RequestSuccess([_event]));
    await pumpEventQueue();
    expect(api.markAsReadCount, 1);

    // Once is enough for the pages of one list.
    final more = controller.fetchNotificationList();
    api.requests.last.complete(RequestSuccess([_job]));
    await more;
    expect(api.markAsReadCount, 1);

    final refresh = controller.refreshNotificationList();
    api.requests.last.complete(
      RequestSuccess([
        const AppNotification(id: 3, type: 'EVENT_START', isRead: false),
        _event,
      ]),
    );
    await refresh;
    await pumpEventQueue();
    expect(api.markAsReadCount, 2);
  });

  group('offset pages after the list changes', () {
    Future<NotificationsViewController> loadTwoPages(_OffsetApi server) async {
      Get.reset();
      Get.put<ApiClient>(server);
      final controller = Get.put(NotificationsViewController());
      await Future<void>.delayed(Duration.zero);
      await controller.fetchNotificationList();
      expect(controller.filteredNotifications, hasLength(40));
      return controller;
    }

    Future<void> loadRest(NotificationsViewController controller) async {
      while (controller.hasNextPage) {
        await controller.fetchNotificationList();
      }
    }

    test('deleting a loaded alarm does not skip the next one', () async {
      final server = _OffsetApi(45);
      final controller = await loadTwoPages(server);

      await controller.deleteNotification(1000);
      await controller.deleteNotification(980);
      await loadRest(controller);

      final shown = controller.filteredNotifications.map((alarm) => alarm.id);
      expect(shown, server.alarms.map((alarm) => alarm.id));
    });

    test('alarms that arrive meanwhile are not shown twice', () async {
      final server = _OffsetApi(45);
      final controller = await loadTwoPages(server);

      server.alarms.insertAll(0, [
        const AppNotification(id: 2001, type: 'EVENT_START', isRead: false),
        const AppNotification(id: 2002, type: 'EVENT_START', isRead: false),
      ]);
      await loadRest(controller);

      final shown = controller.filteredNotifications.map((alarm) => alarm.id);
      expect(shown, [for (var id = 1000; id > 955; id--) id]);
    });
  });
}
