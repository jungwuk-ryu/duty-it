import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

class _Api extends ApiClient {
  @override
  void onInit() {}

  final calls = <String>[];

  /// The bookmarks as the server keeps them.
  final bookmarks = <int, bool>{};

  /// Holds each bookmark change until the test lets it through.
  Completer<void>? holdToggle;
  RequestResult<bool>? toggleResult;

  final subscriptions = <NotificationSubscription>[];
  Object? subscriptionsError;

  /// Holds each list of alerts, as it was when asked for, until the test
  /// lets it through.
  var holdSubscriptions = false;
  final heldSubscriptions = <Completer<void>>[];
  RequestResult<NotificationSubscription>? createResult;
  var deleteSucceeds = true;

  @override
  Future<RequestResult<bool>> toggleCompanyBookmark(int companyId) async {
    calls.add('toggle $companyId');
    await holdToggle?.future;
    if (toggleResult case final result?) return result;
    final now = !(bookmarks[companyId] ?? false);
    bookmarks[companyId] = now;
    return RequestSuccess(now);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async {
    calls.add('subscriptions ${type?.serverValue}');
    if (subscriptionsError case final error?) throw error;
    final answer = [...subscriptions];
    if (holdSubscriptions) {
      final hold = Completer<void>();
      heldSubscriptions.add(hold);
      await hold.future;
    }
    return RequestSuccess(answer);
  }

  @override
  Future<RequestResult<NotificationSubscription>> createSubscription(
    NotificationSubscriptionDraft draft,
  ) async {
    calls.add('create ${jsonEncode(draft.toCreateJson())}');
    if (createResult case final result?) return result;
    final created = NotificationSubscription(
      id: 100 + subscriptions.length,
      type: draft.type,
      company: draft.company,
    );
    subscriptions.add(created);
    return RequestSuccess(created);
  }

  @override
  Future<RequestResult<bool>> deleteSubscription(int subscriptionId) async {
    calls.add('delete $subscriptionId');
    if (!deleteSucceeds) return RequestFail(null);
    subscriptions.removeWhere((s) => s.id == subscriptionId);
    return RequestSuccess(true);
  }
}

typedef _Message = ({String text, Widget? button});

class _Harness {
  final api = _Api();
  String? uid = 'nurse-a';
  var logins = 0;
  final messages = <_Message>[];
  final events = <String>[];
  var permission = PermissionStatus.granted;
  var permissionRequests = 0;
  var pushOff = false;

  late final service = CompanyService(
    api: () => api,
    currentUid: () => uid,
    pushTurnedOff: () => pushOff,
    openLogin: () => logins++,
    showMessage: (text, {mainButton}) =>
        messages.add((text: text, button: mainButton)),
    requestPermission: () async {
      permissionRequests++;
      return permission;
    },
    log: (name, parameters) => events.add('$name ${parameters['company_id']}'),
  );

  List<String> get texts => [for (final message in messages) message.text];
}

RequestFail _serverSays(String message) => RequestFail(
  Response(
    statusCode: 400,
    bodyString: jsonEncode({
      'code': 'BAD_REQUEST',
      'message': message,
      'timestamp': '2026-12-12T09:00:00',
    }),
  ),
);

const _hanbit = Company(id: 7, name: '한빛병원');

NotificationSubscription _alert(int id, Company company) =>
    NotificationSubscription(
      id: id,
      type: NotificationSubscriptionType.jobCompany,
      company: NotificationCompany.of(company),
    );

/// Taps a snack bar's action as the user would.
Future<void> _tap(WidgetTester tester, _Message message) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: Center(child: message.button))),
  );
  await tester.tap(find.byWidget(message.button!));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final haptics = <String>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('a guest', () {
    test('is asked to sign in before bookmarking or turning on alerts', () async {
      final harness = _Harness()..uid = null;

      expect(await harness.service.toggleBookmark(_hanbit), isNull);
      expect(await harness.service.toggleAlert(_hanbit), isNull);

      expect(harness.logins, 2);
      expect(harness.api.calls, isEmpty);
      expect(harness.service.isBookmarked(_hanbit), isFalse);
    });

    test('sees no alerts and loads none', () async {
      final harness = _Harness()..uid = null;

      await harness.service.loadAlerts();

      expect(harness.api.calls, isEmpty);
      expect(harness.service.alertsLoaded.value, isFalse);
    });
  });

  group('bookmarking a company', () {
    test('shows at once, and stays once the server agrees', () async {
      final harness = _Harness();
      final service = harness.service;
      final changes = <CompanyBookmarkChange>[];
      service.changes.listen(changes.add);
      harness.api.holdToggle = Completer();

      final toggle = service.toggleBookmark(_hanbit);
      expect(service.isBookmarked(_hanbit), isTrue);
      expect(service.isBookmarkBusy(_hanbit.id), isTrue);
      expect(haptics, ['HapticFeedbackType.lightImpact']);

      // A second tap while the first is on its way changes nothing.
      expect(await service.toggleBookmark(_hanbit), isNull);
      expect(harness.api.calls, ['toggle 7']);

      harness.api.holdToggle!.complete();
      expect(await toggle, isTrue);
      await pumpEventQueue();

      expect(service.isBookmarked(_hanbit), isTrue);
      expect(service.isBookmarkBusy(_hanbit.id), isFalse);
      expect(changes, [(company: _hanbit, isBookmarked: true)]);
      expect(harness.events, ['company_bookmark 7']);
    });

    test('offers the company’s new-posting alerts', () async {
      final harness = _Harness();

      await harness.service.toggleBookmark(_hanbit);

      expect(harness.api.calls, ['toggle 7', 'subscriptions JOB_COMPANY']);
      expect(harness.texts, ['북마크했어요. 새 공고 알림도 받아 볼까요?']);
      expect(harness.messages.single.button, isNotNull);
    });

    testWidgets('turns the alert on from that offer', (tester) async {
      final harness = _Harness();
      await tester.runAsync(() => harness.service.toggleBookmark(_hanbit));

      await _tap(tester, harness.messages.single);
      await tester.runAsync(pumpEventQueue);

      expect(
        harness.api.calls.last,
        'create {"type":"JOB_COMPANY","companyId":7}',
      );
      expect(harness.service.hasAlert(_hanbit.id), isTrue);
      expect(harness.texts.last, '한빛병원에 새 공고가 올라오면 알려드릴게요.');
    });

    test('offers nothing when the alert is already on', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));

      await harness.service.toggleBookmark(_hanbit);

      expect(harness.texts, isEmpty);
      expect(harness.service.hasAlert(_hanbit.id), isTrue);
    });

    test('offers nothing where the screen shows the alert itself', () async {
      final harness = _Harness();

      await harness.service.toggleBookmark(_hanbit, offerAlert: false);

      expect(harness.api.calls, ['toggle 7']);
      expect(harness.texts, isEmpty);
    });

    test('goes back as it was when the server refuses', () async {
      final harness = _Harness();
      final changes = <CompanyBookmarkChange>[];
      harness.service.changes.listen(changes.add);
      harness.api.toggleResult = _serverSays('존재하지 않는 회사입니다');

      expect(await harness.service.toggleBookmark(_hanbit), isNull);
      await pumpEventQueue();

      expect(harness.service.isBookmarked(_hanbit), isFalse);
      expect(harness.service.isBookmarkBusy(_hanbit.id), isFalse);
      expect(harness.texts, ['존재하지 않는 회사입니다']);
      expect(changes, isEmpty);

      harness.api.toggleResult = RequestFail(null);
      await harness.service.toggleBookmark(_hanbit);
      expect(harness.texts.last, '북마크를 바꾸지 못했어요.');
    });
  });

  group('removing a bookmark', () {
    testWidgets('can be undone from the snack bar', (tester) async {
      final harness = _Harness();
      const bookmarked = Company(id: 7, name: '한빛병원', isBookmarked: true);
      harness.api.bookmarks[7] = true;

      final now = await tester.runAsync(
        () => harness.service.toggleBookmark(bookmarked),
      );
      expect(now, isFalse);
      expect(harness.service.isBookmarked(bookmarked), isFalse);
      expect(harness.texts, ['북마크를 해제했어요.']);
      expect(harness.events, ['company_unbookmark 7']);

      await _tap(tester, harness.messages.single);
      await tester.runAsync(pumpEventQueue);

      expect(harness.service.isBookmarked(bookmarked), isTrue);
      expect(harness.api.bookmarks[7], isTrue);
      // Undoing is not a new bookmark, so it offers no alert.
      expect(harness.texts, ['북마크를 해제했어요.']);
      expect(harness.api.calls, ['toggle 7', 'toggle 7']);
    });
  });

  group('the company alert', () {
    test('turns on, and says when it will come', () async {
      final harness = _Harness();

      expect(await harness.service.toggleAlert(_hanbit), isTrue);

      expect(harness.api.calls, [
        'subscriptions JOB_COMPANY',
        'create {"type":"JOB_COMPANY","companyId":7}',
      ]);
      expect(harness.service.hasAlert(_hanbit.id), isTrue);
      expect(harness.service.isAlertBusy(_hanbit.id), isFalse);
      expect(harness.permissionRequests, 1);
      expect(harness.events, ['company_alert_on 7']);
      expect(harness.texts, ['한빛병원에 새 공고가 올라오면 알려드릴게요.']);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
    });

    test('says so when the device does not let notifications through', () async {
      final harness = _Harness()..permission = PermissionStatus.permanentlyDenied;

      expect(await harness.service.toggleAlert(_hanbit), isTrue);

      expect(harness.texts, ['알림을 켰어요. 기기 설정에서 듀잇 알림을 허용해 주세요.']);
    });

    test('says so when push is off in the app’s settings', () async {
      final harness = _Harness()..pushOff = true;

      expect(await harness.service.toggleAlert(_hanbit), isTrue);

      expect(harness.texts, ['알림을 켰어요. 앱 설정에서 푸시 알림도 켜 주세요.']);
      expect(harness.messages.single.button, isNotNull);
    });

    test('turns off', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));

      expect(await harness.service.toggleAlert(_hanbit), isFalse);

      expect(harness.api.calls, ['subscriptions JOB_COMPANY', 'delete 90']);
      expect(harness.service.hasAlert(_hanbit.id), isFalse);
      expect(harness.texts, ['한빛병원 새 공고 알림을 껐어요.']);
      expect(harness.events, ['company_alert_off 7']);
    });

    test('turned off elsewhere meanwhile is said to be off', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));
      await harness.service.loadAlerts();
      // Then turned off in the alert settings: the server knows it no more.
      harness.api.subscriptions.clear();
      harness.api.deleteSucceeds = false;

      expect(await harness.service.toggleAlert(_hanbit), isFalse);

      expect(harness.api.calls, [
        'subscriptions JOB_COMPANY',
        'delete 90',
        'subscriptions JOB_COMPANY',
      ]);
      expect(harness.service.hasAlert(_hanbit.id), isFalse);
      expect(harness.texts, ['한빛병원 새 공고 알림은 이미 꺼져 있어요.']);
    });

    test('stays on when it cannot be turned off', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));
      harness.api.deleteSucceeds = false;

      expect(await harness.service.toggleAlert(_hanbit), isNull);

      expect(harness.service.hasAlert(_hanbit.id), isTrue);
      expect(harness.texts, ['알림을 끄지 못했어요. 다시 시도해 주세요.']);
    });

    test('turned on on another device just shows as on', () async {
      final harness = _Harness();
      await harness.service.loadAlerts();
      // Meanwhile the user turned it on elsewhere.
      harness.api.subscriptions.add(_alert(90, _hanbit));
      harness.api.createResult = _serverSays('이미 해당 회사를 구독 중입니다');

      expect(await harness.service.toggleAlert(_hanbit), isTrue);

      expect(harness.service.hasAlert(_hanbit.id), isTrue);
      expect(harness.texts, isEmpty);
    });

    test('that fails to turn on says why', () async {
      final harness = _Harness();
      harness.api.createResult = _serverSays('구독은 최대 50개까지 등록할 수 있습니다');

      expect(await harness.service.toggleAlert(_hanbit), isNull);

      expect(harness.service.hasAlert(_hanbit.id), isFalse);
      expect(harness.texts, ['구독은 최대 50개까지 등록할 수 있습니다']);
      expect(harness.permissionRequests, 0);
    });
  });

  group('alerts load', () {
    test('once per account, unless forced', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));

      await Future.wait([
        harness.service.loadAlerts(),
        harness.service.loadAlerts(),
      ]);
      await harness.service.loadAlerts();
      expect(harness.api.calls, ['subscriptions JOB_COMPANY']);

      await harness.service.loadAlerts(force: true);
      expect(harness.api.calls, [
        'subscriptions JOB_COMPANY',
        'subscriptions JOB_COMPANY',
      ]);
      expect(harness.service.hasAlert(_hanbit.id), isTrue);
    });

    test('forced, in place of an older answer still on its way', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));
      harness.api.holdSubscriptions = true;

      final older = harness.service.loadAlerts();
      // Turned off in the alert settings before that answer came.
      harness.api.subscriptions.clear();
      final newer = harness.service.loadAlerts(force: true);

      harness.api.heldSubscriptions[1].complete();
      await newer;
      harness.api.heldSubscriptions[0].complete();
      await older;

      expect(harness.service.alertsLoaded.value, isTrue);
      expect(harness.service.hasAlert(_hanbit.id), isFalse);
    });

    test('keep an alert turned on while they load', () async {
      final harness = _Harness();
      await harness.service.loadAlerts();
      harness.api.holdSubscriptions = true;

      final load = harness.service.loadAlerts(force: true);
      expect(await harness.service.toggleAlert(_hanbit), isTrue);
      // The list the server gave before the alert was turned on.
      harness.api.heldSubscriptions.single.complete();
      await load;

      expect(harness.service.hasAlert(_hanbit.id), isTrue);
    });

    test('again once another screen changed them', () async {
      final harness = _Harness();
      // With no company screen opened yet, there is nothing to catch up.
      CompanyService.alertsChanged();
      expect(harness.api.calls, isEmpty);

      Get.put(harness.service);
      addTearDown(Get.reset);
      harness.api.subscriptions.add(_alert(90, _hanbit));
      await harness.service.loadAlerts();
      harness.api.subscriptions.clear();

      CompanyService.alertsChanged();
      await pumpEventQueue();

      expect(harness.api.calls, [
        'subscriptions JOB_COMPANY',
        'subscriptions JOB_COMPANY',
      ]);
      expect(harness.service.hasAlert(_hanbit.id), isFalse);
    });
  });

  test('alerts that failed to load are asked for again', () async {
    final harness = _Harness();
    harness.api.subscriptionsError = const SocketException('offline');

    await harness.service.loadAlerts();
    expect(harness.service.alertsLoaded.value, isFalse);

    harness.api.subscriptionsError = null;
    harness.api.subscriptions.add(_alert(90, _hanbit));
    await harness.service.loadAlerts();
    expect(harness.service.alertsLoaded.value, isTrue);
    expect(harness.service.hasAlert(_hanbit.id), isTrue);
  });

  group('another account', () {
    test('does not see what the last one bookmarked or follows', () async {
      final harness = _Harness();
      harness.api.subscriptions.add(_alert(90, _hanbit));
      await harness.service.toggleBookmark(_hanbit);
      expect(harness.service.isBookmarked(_hanbit), isTrue);
      expect(harness.service.hasAlert(_hanbit.id), isTrue);

      harness.uid = 'nurse-b';

      expect(harness.service.isBookmarked(_hanbit), isFalse);
      expect(harness.service.hasAlert(_hanbit.id), isFalse);

      harness.api.subscriptions.clear();
      await harness.service.loadAlerts();
      expect(harness.service.hasAlert(_hanbit.id), isFalse);
      expect(harness.service.alertsLoaded.value, isTrue);
    });

    test('is not handed an answer meant for the last one', () async {
      final harness = _Harness();
      final changes = <CompanyBookmarkChange>[];
      harness.service.changes.listen(changes.add);
      harness.api.holdToggle = Completer();

      final toggle = harness.service.toggleBookmark(_hanbit);
      harness.uid = null;
      harness.api.holdToggle!.complete();

      expect(await toggle, isNull);
      await pumpEventQueue();
      expect(changes, isEmpty);
      expect(harness.texts, isEmpty);
    });
  });

  test('takes what the server says, except of a bookmark on its way', () async {
    final harness = _Harness();
    final service = harness.service;
    const other = Company(id: 8, name: '새빛병원');
    harness.api.holdToggle = Completer();

    final toggle = service.toggleBookmark(_hanbit, offerAlert: false);
    service.remember([
      _hanbit.copyWith(isBookmarked: false),
      other.copyWith(isBookmarked: true),
    ], since: service.mark);

    expect(service.isBookmarked(_hanbit), isTrue);
    expect(service.isBookmarked(other), isTrue);

    harness.api.holdToggle!.complete();
    await toggle;
    service.remember([other], since: service.mark);
    expect(service.isBookmarked(other), isFalse);
  });

  test(
    'an answer asked for before a bookmark changed does not undo it',
    () async {
      final harness = _Harness();
      final service = harness.service;
      final asked = service.mark;

      // The bookmark is made while the server is still answering.
      await service.toggleBookmark(_hanbit, offerAlert: false);
      service.remember([_hanbit.copyWith(isBookmarked: false)], since: asked);
      expect(service.isBookmarked(_hanbit), isTrue);

      // An answer asked for after it is the latest again.
      final askedAfter = service.mark;
      service.remember([
        _hanbit.copyWith(isBookmarked: false),
      ], since: askedAfter);
      expect(service.isBookmarked(_hanbit), isFalse);
    },
  );
}
