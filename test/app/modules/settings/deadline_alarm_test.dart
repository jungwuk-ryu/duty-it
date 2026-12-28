import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/modules/settings/models/deadline_alarm.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_settings_view.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

const _usual = DeadlineAlarmSettings(
  daysBefore: {3, 1},
  hour: 9,
  applicationStart: true,
  postingChanged: true,
);

class _Settings extends NotificationSettingsController {
  @override
  // Loaded by hand, without device permissions or the account.
  // ignore: must_call_super
  void onInit() {}

  final push = true.obs;
  final bookmarks = true.obs;

  @override
  bool get pushNoti => push.value;
  @override
  bool get bookmarkNoti => bookmarks.value;
  @override
  Future<void> togglePushNoti() async => push.toggle();
}

class _Auth extends AuthService {
  @override
  String? profileUid = 'A';
  @override
  // Keep this fixture independent of Firebase and account storage.
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => true;
  @override
  AppUser? get appUser =>
      const AppUser(id: 1, alarmSettings: AlarmSettings(push: true));
  @override
  Future<AppUser?> ensureAppUserLoaded() async => appUser;
}

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  @override
  void onInit() {}

  /// Null for a server that has no say in deadlines.
  DeadlineAlarmSettings? stored = _usual;
  List<UpcomingDeadlineAlarm> next = [];
  final saved = <DeadlineAlarmSettings>[];
  bool refuses = false;

  /// Holds back each save until it completes.
  Completer<void>? held;

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess(const []);

  @override
  Future<RequestResult<DeadlineAlarmSettings>> getDeadlineAlarms() async =>
      switch (stored) {
        null => RequestFail(const Response(statusCode: 404)),
        final stored => RequestSuccess(stored),
      };

  @override
  Future<RequestResult<DeadlineAlarmSettings>> saveDeadlineAlarms(
    DeadlineAlarmSettings settings,
  ) async {
    saved.add(settings);
    await held?.future;
    if (refuses) return RequestFail(null);
    return RequestSuccess(stored = settings);
  }

  @override
  Future<RequestResult<List<UpcomingDeadlineAlarm>>>
  getUpcomingDeadlineAlarms() async => RequestSuccess(next);
}

UpcomingDeadlineAlarm _alarm(String at, String title, String body, int id) =>
    UpcomingDeadlineAlarm.fromJson({
      'at': at,
      'kind': 'DEADLINE',
      'title': title,
      'body': body,
      'target': {'targetType': 'JOB_POSTING', 'id': id},
    });

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

  late _Api api;
  late _Auth auth;
  late _Settings settings;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    messenger.setMockMethodCallHandler(permissions, (_) async => 1);
    api = Get.put<ApiClient>(_Api()) as _Api;
    auth = Get.put<AuthService>(_Auth()) as _Auth;
    settings =
        Get.put<NotificationSettingsController>(_Settings()) as _Settings;
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(permissions, null);
    Get.reset();
  });

  test('says in a line when deadlines are told', () {
    expect(_usual.summary, '3일 전·하루 전 아침 9시');
    expect(
      _usual.copyWith(daysBefore: {0, 7}, hour: 20).summary,
      '일주일 전·당일 저녁 8시',
    );
    final none = _usual.copyWith(daysBefore: {});
    expect(none.summary, '접수가 시작되거나 공고가 바뀔 때만');
    expect(none.copyWith(applicationStart: false).summary, '공고가 바뀔 때만');
    expect(none.copyWith(postingChanged: false).summary, '접수가 시작될 때만');
    expect(
      none.copyWith(applicationStart: false, postingChanged: false).summary,
      '꺼져 있어요',
    );
  });

  test('is read and written as the server has it', () {
    const json = {
      'daysBefore': [7, 0],
      'hour': 12,
      'applicationStart': false,
      'postingChanged': true,
    };
    final read = DeadlineAlarmSettings.fromJson(json);
    expect(read.daysBefore, {0, 7});
    expect(read.toJson(), json);

    final alarm = _alarm('2027-01-05T09:00:00', '가람대학교병원', '채용 마감 3일 전', 42);
    expect(alarm.at, DateTime.utc(2027, 1, 5, 9));
    expect(PushTarget.fromData(alarm.push), const JobPushTarget(42));

    // What follows from applying leads to the application.
    final interview = UpcomingDeadlineAlarm.fromJson({
      'at': '2027-01-13T20:00:00',
      'kind': 'INTERVIEW',
      'title': '가람대학교병원',
      'body': '내일 면접',
      'target': {'targetType': 'JOB_POSTING', 'id': 42},
    });
    expect(
      PushTarget.fromData(interview.push),
      const LinkPushTarget(CandidacyLink(42)),
    );
  });

  test('choices made while one is saved are saved together after it', () async {
    await settings.refreshSettings();
    expect(settings.deadlines.value, _usual);

    final held = api.held = Completer();
    final first = settings.changeDeadlines(_usual.copyWith(hour: 12));
    unawaited(settings.changeDeadlines(_usual.copyWith(hour: 20)));
    final last = _usual.copyWith(hour: 20, daysBefore: {7});
    unawaited(settings.changeDeadlines(last));
    expect(settings.deadlines.value, last);
    held.complete();
    await first;

    expect(api.saved, [_usual.copyWith(hour: 12), last]);
    expect(settings.deadlines.value, last);
    expect(api.stored, last);
  });

  testWidgets('a choice that cannot be saved goes back', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        home: const Scaffold(),
      ),
    );
    await settings.refreshSettings();
    api.refuses = true;
    await settings.changeDeadlines(_usual.copyWith(hour: 12));
    await tester.pump();
    expect(settings.deadlines.value, _usual);
    expect(find.text('마감 알림을 바꾸지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  test('another account does not see what this one chose', () async {
    await settings.refreshSettings();
    final held = api.held = Completer();
    final change = settings.changeDeadlines(_usual.copyWith(hour: 12));
    auth.profileUid = 'B';
    api.stored = null;
    await settings.refreshSettings();
    held.complete();
    await change;
    expect(settings.deadlines.value, isNull);
    expect(api.saved, hasLength(1));
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await settings.refreshSettings();
    await tester.pumpWidget(
      const GetMaterialApp(home: NotificationSettingsView()),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a server without them leaves the page as it was', (
    tester,
  ) async {
    api.stored = null;
    await open(tester);
    expect(find.text('마감 알림'), findsNothing);
    expect(find.text('북마크한 행사·봉사의 일정과 마감 안내'), findsOneWidget);
  });

  testWidgets('the row says when, and waits for bookmark alarms', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('북마크한 행사·채용공고·봉사의 일정과 마감 안내'), findsOneWidget);
    expect(find.text('3일 전·하루 전 아침 9시'), findsOneWidget);

    settings.bookmarks.value = false;
    await tester.pumpAndSettle();
    expect(find.text('북마크 알림을 켜면 알려드려요'), findsOneWidget);
    await tester.tap(find.text('마감 알림'));
    await tester.pumpAndSettle();
    expect(find.text('언제 알려줄까요'), findsNothing);
  });

  testWidgets('each choice is saved at once and shows what comes next', (
    tester,
  ) async {
    api.next = [
      _alarm('2099-01-05T09:00:00', '가람대학교병원', '채용 마감 3일 전', 42),
      _alarm('2099-01-07T20:00:00', '한빛병원', '채용 마감 하루 전', 43),
    ];
    await open(tester);
    await tester.tap(find.text('마감 알림'));
    await tester.pumpAndSettle();
    expect(find.text('1월 5일 (월)'), findsOneWidget);
    expect(find.text('가람대학교병원'), findsOneWidget);
    expect(find.text('채용 마감 하루 전'), findsOneWidget);

    await tester.tap(find.text('일주일 전'));
    await tester.pumpAndSettle();
    expect(api.saved.last.daysBefore, {7, 3, 1});
    await tester.tap(find.text('3일 전'));
    await tester.pumpAndSettle();
    expect(api.saved.last.daysBefore, {7, 1});

    // Whoever is told at noon hears too late of what closes before that.
    final late = findTextContaining('당일 알림이 오지 않아요');
    await tester.tap(find.text('당일'));
    await tester.pumpAndSettle();
    expect(late, findsNothing);
    await tester.tap(find.text('낮 12시'));
    await tester.pumpAndSettle();
    expect(api.saved.last.hour, 12);
    expect(late, findsOneWidget);

    await tester.tap(find.text('접수가 시작될 때'));
    await tester.pumpAndSettle();
    expect(api.saved.last.applicationStart, isFalse);

    api.next = [];
    await tester.tap(find.text('공고가 바뀔 때'));
    await tester.pumpAndSettle();
    expect(api.saved.last.postingChanged, isFalse);
    expect(findText('지금 고른 때에는 올 알림이 없어요'), findsOneWidget);
  });

  testWidgets('says that nothing comes while push is off', (tester) async {
    settings.push.value = false;
    api.next = [_alarm('2099-01-05T09:00:00', '가람대학교병원', '채용 마감 3일 전', 42)];
    await open(tester);
    await tester.tap(find.text('마감 알림'));
    await tester.pumpAndSettle();
    expect(find.text('가람대학교병원'), findsNothing);

    await tester.tap(find.text('푸시 알림이 꺼져 있어요'));
    await tester.pumpAndSettle();
    expect(settings.pushNoti, isTrue);
    expect(find.text('가람대학교병원'), findsOneWidget);
  });
}
